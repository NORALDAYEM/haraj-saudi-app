import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../ui.dart';
import 'settings.dart' show pickAndUploadAdminImage;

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
    final noteCtrl = TextEditingController();
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إجراء على البلاغ'),
        content: TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'dismissed'), child: const Text('لا مخالفة')),
          if (isListing)
            FilledButton(onPressed: () => Navigator.pop(ctx, 'hide_listing'), child: const Text('إخفاء الإعلان')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AdminColors.danger),
            onPressed: () => Navigator.pop(ctx, 'ban_user'),
            child: const Text('حظر المستخدم'),
          ),
        ],
      ),
    );
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (choice == null || !mounted) return;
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
                            'المبلّغ: ${r['reporterName']} ${r['reporterPhone']}\n'
                            '${isListing ? 'صاحب الإعلان: ${t['ownerName'] ?? ''} ${t['ownerPhone'] ?? ''}\n' : 'جوال المُبلَّغ عنه: ${t['phone'] ?? ''}\n'}'
                            '${fmtDate(r['createdAt'])} • عدد البلاغات على نفس الهدف: ${r['sameTarget']}',
                            style: const TextStyle(color: AdminColors.muted, fontSize: 12),
                          ),
                          if (!open)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Pill('${r['status'] == 'resolved' ? 'تم الإجراء' : 'لا مخالفة'} • ${r['closedBy'] ?? ''}',
                                  color: AdminColors.primary),
                            ),
                          if (open) ...[
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed: () => _close(r),
                              icon: const Icon(Icons.gavel_rounded),
                              label: const Text('اتخاذ إجراء'),
                            ),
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
                        subtitle: Text('${fmtNum(it['price'])} عملة • مبيعات ${fmtNum(it['sold'])} • ${it['effect']}'),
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
        child: img.startsWith('https://') ? Image.network(img, width: 26) : Text('${it['emoji']}', style: const TextStyle(fontSize: 22)),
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
    super.dispose();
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
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/cosmetics/$id', {
        'type': _type,
        'name': nameCtrl.text.trim(),
        'price': int.tryParse(priceCtrl.text.trim()) ?? 0,
        'rarity': _rarity,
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
    final effects = [for (final e in (widget.meta['effects'] as List? ?? const ['none'])) e.toString()];
    const effectLabels = {'none': 'بدون', 'shine': 'لمعان', 'glow': 'توهج', 'rainbow': 'ألوان متحركة', 'pulse': 'نبض'};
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
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in _palette)
                  GestureDetector(
                    onTap: () => setState(() => _colors.contains(c) ? _colors.remove(c) : _colors.add(c)),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: _hex(c),
                        shape: BoxShape.circle,
                        border: Border.all(color: _colors.contains(c) ? AdminColors.primary : AdminColors.border, width: _colors.contains(c) ? 3 : 1),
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
            Row(
              children: [
                if (_imageUrl.isNotEmpty)
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(_imageUrl, width: 48, height: 48, fit: BoxFit.cover)),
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
            FilledButton.icon(
              onPressed: _busy ? null : _save,
              icon: const Icon(Icons.save_rounded),
              label: Text(_busy ? 'جاري الحفظ...' : 'حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}

// يُستخدم للأخطاء في هذه الصفحة.
String commerceError(Object e) => adminError(e);
