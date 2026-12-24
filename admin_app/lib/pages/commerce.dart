import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';
import 'account_forms.dart';
import 'settings.dart' show pickAndUploadAdminImage;
import '../plate_view.dart';
import 'requests.dart' show vehicleNames;
import 'users.dart' show askText, readNumber;

Color _hex(String v, [Color f = AdminColors.gold]) =>
    RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v) ? Color(int.parse('FF${v.substring(1)}', radix: 16)) : f;

// ─────────────────────────── البلاغات ───────────────────────────

class ReportsPage extends StatefulWidget {
  final AdminSession session;
  const ReportsPage({super.key, required this.session});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  static const _filters = {'open': 'مفتوحة', 'closed': 'مغلقة', 'all': 'الكل'};
  String _status = 'open';
  final _key = GlobalKey<LoaderState>();

  Future<void> _close(Map<String, dynamic> r) async {
    final isListing = r['targetType'] == 'listing';
    final t = asMap(r['target']);
    final name = isListing ? '${t['title'] ?? 'إعلان محذوف'}' : '${t['name'] ?? 'مستخدم'}';
    final res = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _ReportDialog(target: name, canHide: isListing && widget.session.can('listings.manage'), canBan: widget.session.can('users.ban')),
    );
    if (res == null || !mounted) return;
    final (choice, note) = res;
    if (choice == 'ban_user') {
      final who = isListing ? '${t['ownerName'] ?? 'صاحب الإعلان'}' : name;
      if (!await confirm(context, 'حظر المستخدم؟', 'لن يستطيع «$who» الدخول إلى حسابه حتى يُفك الحظر.', ok: 'حظر', danger: true) || !mounted) return;
    }
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.patch('/api/admin/reports/${r['id']}', {
        'status': choice == 'dismissed' ? 'dismissed' : 'resolved',
        'action': choice == 'dismissed' ? 'none' : choice,
        'note': note,
      }),
      success: 'تم إغلاق البلاغ وإشعار المبلّغين',
    );
    if (ok) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            children: [
              for (final e in _filters.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _status == e.key,
                    onSelected: (_) {
                      setState(() => _status = e.key);
                      _key.currentState?.reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            cacheKey: () => '/api/admin/reports?status=$_status',
            load: () => widget.session.api.get('/api/admin/reports?status=$_status'),
            builder: (context, d, reload) {
              final list = asMapList(d['reports']);
              if (list.isEmpty) return const EmptyView('لا توجد بلاغات', icon: Icons.flag_outlined);
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final r = list[i];
                  final t = asMap(r['target']);
                  final open = r['status'] == 'open';
                  final isListing = r['targetType'] == 'listing';
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(isListing ? Icons.storefront_rounded : Icons.person_rounded,
                                  color: open ? AdminColors.danger : AdminColors.muted),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isListing ? '${t['title'] ?? 'إعلان محذوف'}' : '${t['name'] ?? 'مستخدم'}',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Pill('${r['reasonLabel']}', color: AdminColors.danger),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if ((r['details']?.toString() ?? '').isNotEmpty) Text('«${r['details']}»'),
                          Text(
                            'المبلّغ: ${r['reporterName']} ${ltr(r['reporterPhone'])}\n'
                            '${isListing ? 'صاحب الإعلان: ${t['ownerName'] ?? ''} ${ltr(t['ownerPhone'])}\n' : 'جوال المُبلَّغ عنه: ${ltr(t['phone'])}\n'}'
                            '${fmtDate(r['createdAt'])} • عدد البلاغات على نفس الهدف: ${r['sameTarget']}',
                            style: const TextStyle(color: AdminColors.muted, fontSize: 12),
                          ),
                          if (!open)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Pill('${r['status'] == 'resolved' ? 'تم الإجراء' : 'لا مخالفة'} • ${r['closedBy'] ?? ''}',
                                  color: AdminColors.primary),
                            ),
                          if (open && widget.session.can('reports.manage')) ...[
                            const SizedBox(height: 8),
                            ActionButton(label: 'اتخاذ إجراء', icon: Icons.gavel_rounded, onPressed: () => _close(r)),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ReportDialog extends StatefulWidget {
  final String target;
  final bool canHide;
  final bool canBan;
  const _ReportDialog({required this.target, required this.canHide, required this.canBan});

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _done(String choice) => Navigator.pop(context, (choice, _note.text.trim()));

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('بلاغ على «${widget.target}»', maxLines: 2, overflow: TextOverflow.ellipsis),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
          TextField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
          const SizedBox(height: 4),
          OutlinedButton(onPressed: () => _done('dismissed'), child: const Text('لا مخالفة')),
          if (widget.canHide) FilledButton(onPressed: () => _done('hide_listing'), child: const Text('إخفاء الإعلان')),
          if (widget.canBan) FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AdminColors.danger),
            onPressed: () => _done('ban_user'),
            child: const Text('حظر المستخدم'),
          ),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('رجوع'))],
      );
}

// ─────────────────────────── متجر تزيين البروفايل ───────────────────────────

class CosmeticsPage extends StatefulWidget {
  final AdminSession session;
  const CosmeticsPage({super.key, required this.session});

  @override
  State<CosmeticsPage> createState() => _CosmeticsPageState();
}

class _CosmeticsPageState extends State<CosmeticsPage> {
  final _key = GlobalKey<LoaderState>();

  Future<void> _edit(Map<String, dynamic>? item, Map<String, dynamic> meta) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AdminColors.surface,
      builder: (_) => _CosmeticEditor(session: widget.session, item: item, meta: meta),
    );
    if (saved == true) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      key: _key,
      session: widget.session,
      cacheKey: () => '/api/admin/cosmetics',
      load: () => widget.session.api.get('/api/admin/cosmetics'),
      builder: (context, d, reload) {
        final items = asMapList(d['items']);
        final types = asMap(d['types']);
        return Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              children: [
                const Text('المستخدمون يشترون هذه الزينة بالعملات الذهبية. كلما ارتفعت الندرة كان الشكل أفخم (حركة ولمعان أقوى).',
                    style: TextStyle(color: AdminColors.muted, fontSize: 12)),
                for (final type in types.keys) ...[
                  SectionHeader('${types[type]}'),
                  for (final it in items.where((x) => x['type'] == type))
                    Card(
                      child: ListTile(
                        onTap: () => _edit(it, d),
                        leading: _preview(it),
                        title: Text('${it['name']}  ${'★' * ((it['rarity'] as num?)?.toInt() ?? 1)}'),
                        subtitle: Text('${fmtNum(it['price'])} عملة • ${((it['durationDays'] as num?) ?? 0) > 0 ? '${it['durationDays']} يوم' : 'دائمة'} • مبيعات ${fmtNum(it['sold'])}'),
                        trailing: it['active'] == true ? null : const Pill('موقوف', color: AdminColors.danger),
                      ),
                    ),
                ],
              ],
            ),
            PositionedDirectional(
              end: 16,
              bottom: 16,
              child: FloatingActionButton.extended(
                onPressed: () => _edit(null, d),
                icon: const Icon(Icons.add_rounded),
                label: const Text('قطعة جديدة'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _preview(Map<String, dynamic> it) {
    final cols = [for (final c in (it['colors'] as List? ?? const [])) _hex(c.toString())];
    final img = it['imageUrl']?.toString() ?? '';
    if (it['type'] == 'nameBadge') {
      return CircleAvatar(
        backgroundColor: AdminColors.card,
        child: img.startsWith('https://') ? NetImage(img, width: 26, height: 26, fit: BoxFit.contain) : Text('${it['emoji']}', style: const TextStyle(fontSize: 22)),
      );
    }
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        shape: it['type'] == 'frame' ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: it['type'] == 'frame' ? null : BorderRadius.circular(8),
        gradient: cols.length > 1 ? SweepGradient(colors: [...cols, cols.first]) : null,
        color: cols.length == 1 ? cols.first : null,
        image: img.startsWith('https://') ? DecorationImage(image: NetworkImage(img), fit: BoxFit.cover) : null,
      ),
      child: it['type'] == 'nameStyle' ? const Center(child: Text('أ', style: TextStyle(fontWeight: FontWeight.w900))) : null,
    );
  }
}

class _CosmeticEditor extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic>? item;
  final Map<String, dynamic> meta;
  const _CosmeticEditor({required this.session, required this.item, required this.meta});

  @override
  State<_CosmeticEditor> createState() => _CosmeticEditorState();
}

class _CosmeticEditorState extends State<_CosmeticEditor> {
  static const _palette = ['#CD7F32', '#C0C8D2', '#F5B942', '#FFE08A', '#38BDF8', '#A78BFA', '#EC4899', '#34D399', '#F87171', '#22D3EE', '#7C3AED', '#FFFFFF'];
  late final bool _isNew = widget.item == null;
  late final idCtrl = TextEditingController(text: widget.item?['id']?.toString() ?? '');
  late final nameCtrl = TextEditingController(text: widget.item?['name']?.toString() ?? '');
  late final priceCtrl = TextEditingController(text: '${widget.item?['price'] ?? 100}');
  late final emojiCtrl = TextEditingController(text: widget.item?['emoji']?.toString() ?? '');
  late final daysCtrl = TextEditingController(text: '${widget.item?['durationDays'] ?? 0}');
  late String _type = widget.item?['type']?.toString() ?? 'frame';
  late int _rarity = (widget.item?['rarity'] as num?)?.toInt() ?? 1;
  late String _effect = widget.item?['effect']?.toString() ?? 'none';
  late List<String> _colors = [for (final c in (widget.item?['colors'] as List? ?? const ['#F5B942'])) c.toString()];
  late String _imageUrl = widget.item?['imageUrl']?.toString() ?? '';
  late bool _active = widget.item?['active'] != false;
  bool _busy = false;

  @override
  void dispose() {
    idCtrl.dispose();
    nameCtrl.dispose();
    priceCtrl.dispose();
    emojiCtrl.dispose();
    daysCtrl.dispose();
    super.dispose();
  }

  Future<void> _withdraw() async {
    if (!await confirm(context, 'سحب «${nameCtrl.text}» من المتجر', 'لا تُباع بعد الآن، وتبقى عند من اشتراها.', ok: 'سحب', danger: true) || !mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.delete('/api/admin/cosmetics/${idCtrl.text.trim()}'), success: 'سُحبت القطعة من المتجر');
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _save() async {
    final id = idCtrl.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z][a-z0-9_]{2,39}$').hasMatch(id)) {
      showMsg(context, 'المعرف بالإنجليزية الصغيرة والأرقام و _', error: true);
      return;
    }
    if (_colors.isEmpty) {
      showMsg(context, 'اختر لوناً واحداً على الأقل', error: true);
      return;
    }
    if (nameCtrl.text.trim().length < 2) {
      showMsg(context, 'اكتب اسم القطعة', error: true);
      return;
    }
    final price = readNumber(context, 'السعر', priceCtrl.text, max: 10000000);
    if (price == null) return;
    final days = readNumber(context, 'المدة بالأيام', daysCtrl.text, max: 3650);
    if (days == null) return;
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/cosmetics/$id', {
        'type': _type,
        'name': nameCtrl.text.trim(),
        'price': price,
        'rarity': _rarity,
        'durationDays': days,
        'effect': _effect,
        'colors': _colors,
        'emoji': emojiCtrl.text.trim(),
        'imageUrl': _imageUrl,
        'active': _active,
      }),
      success: 'تم حفظ القطعة',
    );
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final types = asMap(widget.meta['types']);
    // الحركات المناسبة للنوع المختار فقط (من السيرفر)، مع أسمائها بالعربية.
    final byType = asMap(widget.meta['effectsByType']);
    final effects = byType[_type] is Map
        ? [for (final e in asMap(byType[_type]).keys) e.toString()]
        : [for (final e in (widget.meta['effects'] as List? ?? const ['none'])) e.toString()];
    final effectLabels = {
      'none': 'بدون', 'shine': 'لمعان', 'glow': 'توهج', 'rainbow': 'ألوان متحركة', 'pulse': 'نبض',
      for (final e in asMap(widget.meta['effectLabels']).entries) e.key: '${e.value}',
    };
    if (!effects.contains(_effect) && effects.isNotEmpty) _effect = effects.first;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_isNew ? 'قطعة زينة جديدة' : 'تعديل ${nameCtrl.text}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(controller: idCtrl, enabled: _isNew, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'المعرف (إنجليزي)')),
            const SizedBox(height: 10),
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'الاسم')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'النوع'),
              items: [for (final e in types.entries) DropdownMenuItem(value: e.key, child: Text('${e.value}'))],
              onChanged: (v) => setState(() => _type = v ?? 'frame'),
            ),
            const SizedBox(height: 10),
            TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر بالعملات الذهبية')),
            const SizedBox(height: 10),
            // قطع تنتهي بالأيام (مثل تأثيرات الغلاف) ويُجدَّد شراؤها؛ 0 = ملكية دائمة.
            TextField(
              controller: daysCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'المدة بالأيام (0 = دائمة)', prefixIcon: Icon(Icons.timer_outlined)),
            ),
            const SizedBox(height: 10),
            Text('الندرة (الفخامة): ${'★' * _rarity}'),
            Slider(value: _rarity.toDouble(), min: 1, max: 5, divisions: 4, onChanged: (v) => setState(() => _rarity = v.round())),
            const Text('الحركة'),
            Wrap(
              spacing: 6,
              children: [
                for (final e in effects)
                  ChoiceChip(label: Text(effectLabels[e] ?? e), selected: _effect == e, onSelected: (_) => setState(() => _effect = e)),
              ],
            ),
            const SizedBox(height: 10),
            const Text('الألوان (اضغط للإضافة أو الإزالة)'),
            const SizedBox(height: 6),
            Wrap(
              children: [
                for (final c in _palette)
                  Semantics(
                    button: true,
                    selected: _colors.contains(c),
                    label: 'لون ${ltr(c)}',
                    child: InkResponse(
                      onTap: () => setState(() => _colors.contains(c) ? _colors.remove(c) : _colors.add(c)),
                      child: Container(
                        width: 34,
                        height: 34,
                        margin: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: _hex(c),
                          shape: BoxShape.circle,
                          border: Border.all(color: _colors.contains(c) ? AdminColors.primary : AdminColors.border, width: _colors.contains(c) ? 3 : 1),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (_type == 'nameBadge') ...[
              const SizedBox(height: 10),
              TextField(controller: emojiCtrl, decoration: const InputDecoration(labelText: 'رمز تعبيري (مثل 👑) أو ارفع صورة')),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_imageUrl.isNotEmpty)
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: NetImage(_imageUrl, width: 48, height: 48)),
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          final url = await pickAndUploadAdminImage(context, widget.session, square: true);
                          if (url != null && url.isNotEmpty && mounted) setState(() => _imageUrl = url);
                        },
                  icon: const Icon(Icons.upload_rounded),
                  label: Text(_imageUrl.isEmpty ? 'رفع صورة (اختياري)' : 'تغيير الصورة'),
                ),
                if (_imageUrl.isNotEmpty) TextButton(onPressed: () => setState(() => _imageUrl = ''), child: const Text('إزالة')),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('معروضة في المتجر'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            if (widget.session.can('store.manage'))
              FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.save_rounded),
                label: Text(_busy ? 'جاري الحفظ...' : 'حفظ'),
              ),
            if (!_isNew && widget.item?['active'] != false && widget.session.can('store.delete')) ...[
              const SizedBox(height: 8),
              ActionButton(label: 'سحب من المتجر', icon: Icons.remove_shopping_cart_rounded, outlined: true, danger: true, onPressed: _busy ? null : _withdraw),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── الجهات والسائقون (حراج أعمال) ───────────────────────────

class PartnersPage extends StatefulWidget {
  final AdminSession session;
  const PartnersPage({super.key, required this.session});

  @override
  State<PartnersPage> createState() => _PartnersPageState();
}

class _PartnersPageState extends State<PartnersPage> {
  static const _statuses = {'pending': 'بانتظار المراجعة', 'approved': 'معتمدة', 'rejected': 'مرفوضة', 'suspended': 'موقوفة', 'all': 'الكل'};
  static const _typeIcons = {
    'driver': Icons.local_shipping_rounded,
    'car_showroom': Icons.directions_car_rounded,
    'furniture_showroom': Icons.chair_rounded,
    'real_estate': Icons.apartment_rounded,
    'hotel': Icons.hotel_rounded,
    'merchant': Icons.store_mall_directory_rounded,
    'restaurant': Icons.restaurant_rounded,
    'apartment_owner': Icons.house_rounded,
  };
  String _status = 'pending';
  String _type = '';
  final _key = GlobalKey<LoaderState>();

  Future<void> _open(Map<String, dynamic> p) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _PartnerDetail(session: widget.session, partner: p)),
    );
    if (changed == true) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (widget.session.can('partners.create'))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => NewAccountPage(session: widget.session, business: true)));
                  if (done == true && mounted) {
                    setState(() => _status = 'approved');
                    _key.currentState?.reload();
                  }
                },
                icon: const Icon(Icons.add_business_rounded),
                label: const Text('إضافة حساب أعمال'),
              ),
            ),
          ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            children: [
              for (final e in _statuses.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _status == e.key,
                    onSelected: (_) {
                      setState(() => _status = e.key);
                      _key.currentState?.reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FilterChip(label: const Text('كل الأنواع'), selected: _type.isEmpty, onSelected: (_) {
                  setState(() => _type = '');
                  _key.currentState?.reload();
                }),
              ),
              for (final t in _typeIcons.keys)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilterChip(
                    avatar: Icon(_typeIcons[t], size: 16),
                    label: Text(const {
                      'driver': 'سائقون',
                      'car_showroom': 'معارض سيارات',
                      'furniture_showroom': 'معارض أثاث',
                      'real_estate': 'مكاتب عقار',
                      'hotel': 'فنادق',
                      'merchant': 'تجار',
                      'restaurant': 'مطاعم',
                      'apartment_owner': 'أصحاب شقق',
                    }[t]!),
                    selected: _type == t,
                    onSelected: (_) {
                      setState(() => _type = t);
                      _key.currentState?.reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            cacheKey: () => '/api/admin/partners?status=$_status${_type.isEmpty ? '' : '&type=$_type'}',
            load: () => widget.session.api.get('/api/admin/partners?status=$_status${_type.isEmpty ? '' : '&type=$_type'}'),
            builder: (context, d, reload) {
              final list = asMapList(d['partners']);
              final counts = asMap(d['counts']);
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final e in _statuses.entries.where((e) => e.key != 'all'))
                        Pill('${e.value}: ${fmtNum(counts[e.key] ?? 0)}',
                            color: e.key == 'pending' ? AdminColors.gold : e.key == 'approved' ? AdminColors.primary : AdminColors.muted),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (list.isEmpty) const EmptyView('لا توجد جهات هنا', icon: Icons.business_rounded),
                  for (final p in list)
                    Card(
                      child: ListTile(
                        onTap: () => _open(p),
                        leading: CircleAvatar(child: Icon(_typeIcons[p['type']] ?? Icons.business_rounded)),
                        title: Text('${p['businessName']}'),
                        subtitle: Text('${p['typeLabel']} • ${p['city']} • ${ltr(p['phone'])}\n${fmtDate(p['submittedAt'] ?? p['createdAt'])}'),
                        isThreeLine: true,
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Pill('${_statuses[p['status']] ?? p['status']}',
                                color: p['status'] == 'approved'
                                    ? AdminColors.primary
                                    : p['status'] == 'pending'
                                        ? AdminColors.gold
                                        : AdminColors.danger),
                            if (p['online'] == true) const Text('متصل', style: TextStyle(color: AdminColors.primary, fontSize: 11)),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// متجر حساب الأعمال: أقسامه وموظفوه، وإيقاف موظف بعينه.
class _PartnerStore extends StatefulWidget {
  final AdminSession session;
  final String userId;
  const _PartnerStore({required this.session, required this.userId});

  @override
  State<_PartnerStore> createState() => _PartnerStoreState();
}

class _PartnerStoreState extends State<_PartnerStore> {
  Map<String, dynamic>? _d;
  String? _error;
  String get _base => '/api/admin/partners/${Uri.encodeComponent(widget.userId)}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.session.api.get('$_base/store');
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return Padding(padding: const EdgeInsets.all(16), child: Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!)));
    }
    final labels = asMap(d['permLabels']);
    final sections = asMapList(d['sections']), staff = asMapList(d['staff']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('المتجر'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الأصناف المعروضة: ${fmtNum(d['items'])} • بمكونات أو مقبلات: ${fmtNum(d['withMenu'])} • طلبات السلة: ${fmtNum(d['orders'])}'),
            const SizedBox(height: 8),
            sections.isEmpty
                ? const Text('بلا أقسام')
                : Wrap(spacing: 8, runSpacing: 8, children: [for (final s in sections) Pill('${s['name']} (${s['count']})')]),
          ]),
        ),
      ),
      if (staff.isNotEmpty) const SectionHeader('الموظفون'),
      for (final m in staff)
        Card(
          child: ListTile(
            title: Text([m['name'], m['job']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • ')),
            subtitle: Text('${ltr(m['phone'])}\n${[if (m['perms'] case final List l) for (final x in l) labels['$x'] ?? x].join('، ')}'),
            isThreeLine: true,
            trailing: switch (m['status']) {
              'invited' => const Pill('لم يقبل بعد'),
              'declined' => const Pill('رفض الدعوة'),
              _ when !widget.session.can('partners.suspend') => Pill(m['stopped'] == true ? 'أوقفته الإدارة' : m['status'] == 'paused' ? 'أوقفه المتجر' : 'يعمل'),
              _ => TextButton(
                  onPressed: () async {
                    final stop = m['stopped'] != true;
                    final ok = await runAction(context, widget.session, () => widget.session.api.patch('$_base/staff/${m['id']}', {'stopped': stop}), success: stop ? 'أُوقف الموظف' : 'عاد الموظف للعمل');
                    if (ok) await _load();
                  },
                  child: Text(m['stopped'] == true ? 'إعادة' : 'إيقاف'),
                ),
            },
          ),
        ),
    ]);
  }
}

class _PartnerDetail extends StatelessWidget {
  final AdminSession session;
  final Map<String, dynamic> partner;
  const _PartnerDetail({required this.session, required this.partner});

  Future<void> _review(BuildContext context, String status) async {
    final name = partner['businessName'];
    final text = await askText(
      context,
      switch (status) { 'approved' => 'اعتماد «$name»', 'rejected' => 'رفض طلب «$name»', _ => 'إيقاف حساب «$name»' },
      label: 'ملاحظة تصل لصاحب الحساب (اختياري)',
      ok: switch (status) { 'approved' => 'اعتماد', 'rejected' => 'رفض', _ => 'إيقاف' },
      danger: status != 'approved',
    );
    if (text == null || !context.mounted) return;
    final done = await runAction(
      context,
      session,
      () => session.api.patch('/api/admin/partners/${partner['userId']}', {'status': status, 'note': text}),
      success: 'تم التحديث وإشعار الجهة',
    );
    if (done && context.mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final canReview = session.can('partners.manage');
    final canSuspend = session.can('partners.suspend');
    final docs = asMap(partner['docs']);
    final labels = asMap(partner['docLabels']);
    final vehicle = asMap(partner['vehicle']);
    final loc = asMap(partner['lastLocation']);
    final headers = {if (session.api.token != null) 'Authorization': 'Bearer ${session.api.token}'};
    return Scaffold(
      appBar: AppBar(title: Text('${partner['businessName']}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${partner['typeLabel']} • ${partner['city']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  SelectableText('المالك: ${partner['ownerName']} • ${ltr(partner['phone'])}'),
                  Text('الرصيد: ${fmtNum(partner['balance'])} عملة • رحلات/مبيعات: ${partner['completedJobs'] ?? 0}'),
                  if ((partner['description']?.toString() ?? '').isNotEmpty) Text('${partner['description']}'),
                  if (vehicle.isNotEmpty) ...[
                    Text('السيارة: ${[vehicleNames[vehicle['kind']] ?? vehicle['kind'], vehicle['model'], vehicle['color']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • ')}'),
                    if ('${vehicle['plate'] ?? ''}'.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: PlateView.known(plate: '${vehicle['plate']}', iso: '${vehicle['country'] ?? plateCountryOfPhone('${partner['phone'] ?? ''}')}', kind: '${vehicle['kind']}', width: 190),
                      ),
                  ],
                  if (loc.isNotEmpty) Text('آخر موقع: ${fmtDate(loc['at'])}${loc['speedKmh'] != null ? ' • ${loc['speedKmh']} كم/س' : ''}'),
                  if ((partner['note']?.toString() ?? '').isNotEmpty) Text('ملاحظة: ${partner['note']}', style: const TextStyle(color: AdminColors.gold)),
                ],
              ),
            ),
          ),
          if ('${partner['type']}' != 'driver') _PartnerStore(session: session, userId: '${partner['userId']}'),
          if (session.can('partners.documents')) const SectionHeader('المستندات'),
          for (final e in docs.entries)
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      backgroundColor: Colors.black,
                      appBar: AppBar(title: Text('${labels[e.key] ?? e.key}')),
                      body: InteractiveViewer(maxScale: 6, child: Center(child: Image.network('${e.value}', headers: headers))),
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(
                      aspectRatio: 1.7,
                      child: NetImage('${e.value}', headers: headers, error: const Center(child: Icon(Icons.broken_image_outlined))),
                    ),
                    Padding(padding: const EdgeInsets.all(8), child: Text('${labels[e.key] ?? e.key}', style: const TextStyle(fontWeight: FontWeight.w700))),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          if (partner['status'] == 'suspended' ? canSuspend : canReview && partner['status'] != 'approved')
            ActionButton(
              label: partner['status'] == 'suspended' ? 'إعادة التفعيل' : 'اعتماد',
              icon: Icons.verified_rounded,
              onPressed: () => _review(context, 'approved'),
            ),
          const SizedBox(height: 8),
          if (canReview && partner['status'] == 'pending')
            ActionButton(label: 'رفض', icon: Icons.close_rounded, outlined: true, danger: true, onPressed: () => _review(context, 'rejected')),
          if (canSuspend && partner['status'] == 'approved')
            ActionButton(label: 'إيقاف الحساب', icon: Icons.block_rounded, outlined: true, danger: true, onPressed: () => _review(context, 'suspended')),
        ],
      ),
    );
  }
}


// ─────────────────────────── التعليقات ───────────────────────────

/// مراجعة التعليقات: الهوية الحقيقية تظهر هنا حتى للتعليقات بهوية مخفية.
class CommentsPage extends StatefulWidget {
  final AdminSession session;
  const CommentsPage({super.key, required this.session});

  @override
  State<CommentsPage> createState() => _CommentsPageState();
}

class _CommentsPageState extends State<CommentsPage> {
  static const _filters = {'': 'الأحدث', 'anonymous': 'بهوية مخفية', 'hidden': 'المخفية'};
  String _filter = '';
  final _key = GlobalKey<LoaderState>();

  Future<void> _act(Map<String, dynamic> c, Map<String, dynamic> body, String done) async {
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.patch('/api/admin/comments/${c['id']}', body),
      success: done,
    );
    if (ok) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            children: [
              for (final e in _filters.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _filter == e.key,
                    onSelected: (_) {
                      setState(() => _filter = e.key);
                      _key.currentState?.reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            cacheKey: () => '/api/admin/comments?filter=$_filter',
            load: () => widget.session.api.get('/api/admin/comments?filter=$_filter'),
            builder: (context, d, reload) {
              final list = asMapList(d['comments']);
              if (list.isEmpty) return const EmptyView('لا توجد تعليقات', icon: Icons.forum_outlined);
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final c = list[i];
                  final a = asMap(c['author']);
                  final hidden = c['hidden'] == true;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('${a['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                              ),
                              if (a['anonymous'] == true) const Pill('هوية مخفية', color: AdminColors.info),
                              if (hidden) ...[const SizedBox(width: 4), const Pill('مخفي', color: AdminColors.danger)],
                            ],
                          ),
                          Text('على: ${c['listingTitle'] ?? ''} • ${fmtDate(c['createdAt'])} • ${fmtNum(c['likes'] ?? 0)} إعجاب',
                              style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                          const SizedBox(height: 6),
                          Text(c['text']?.toString() ?? ''),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            children: [
                              if (widget.session.can(hidden ? 'comments.restore' : 'comments.moderate')) ActionButton(
                                label: hidden ? 'إظهار' : 'إخفاء',
                                outlined: true,
                                onPressed: () => _act(c, {'hidden': !hidden}, hidden ? 'تم إظهار التعليق' : 'تم إخفاء التعليق'),
                              ),
                              if (widget.session.can('comments.delete')) ActionButton(
                                label: 'حذف',
                                outlined: true,
                                danger: true,
                                onPressed: () async {
                                  if (!await confirm(context, 'حذف التعليق؟', 'يُحذف تعليق «${a['name'] ?? ''}» وردوده نهائياً.', ok: 'حذف', danger: true) || !mounted) return;
                                  await _act(c, {'delete': true}, 'تم حذف التعليق');
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
