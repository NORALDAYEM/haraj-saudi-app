import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';
import 'sound_player.dart';
import 'storage.dart' show pickMedia;
import 'users.dart' show askText;

/// كل أصوات التطبيق في مكان واحد: النغمات المدمجة والمرفوعة، وأصوات الأحداث، وأين تُستخدم كل نغمة.
class SoundsPage extends StatefulWidget {
  final AdminSession session;
  const SoundsPage({super.key, required this.session});

  @override
  State<SoundsPage> createState() => _SoundsPageState();
}

class _SoundsPageState extends State<SoundsPage> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false;

  /// الحدث ← ما تغيّر فيه (tone / volume).
  final Map<String, Map<String, Object>> _draft = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/sounds'));
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  Future<bool> _run(Future<dynamic> Function() job, String done) async {
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session, () async => job(), success: done);
    if (mounted) setState(() => _busy = false);
    if (ok) await _load();
    return ok;
  }

  Future<void> _add() async {
    final url = await pickMedia(context, widget.session, kind: 'audio', title: 'ملف النغمة');
    if (url == null || url.isEmpty || !mounted) return;
    final name = await askText(context, 'نغمة جديدة', label: 'اسم النغمة', body: 'الأفضل مقطع من 2 إلى 5 ثوانٍ، وحجمه أقل من 1 ميجابايت.', ok: 'إضافة');
    if (name == null || !mounted) return;
    await _run(() => widget.session.api.post('/api/admin/sounds/tones', {'label': name, 'url': url}), 'أُضيفت النغمة');
  }

  Future<void> _rename(Map<String, dynamic> t) async {
    final name = await askText(context, 'اسم النغمة', label: 'الاسم الجديد', body: 'الاسم الحالي: ${t['label']}', ok: 'حفظ');
    if (name == null || !mounted) return;
    await _run(() => widget.session.api.put('/api/admin/sounds/tones/${t['id']}', {'label': name}), 'تغيّر الاسم');
  }

  Future<void> _delete(Map<String, dynamic> t) async {
    if (!await confirm(context, 'حذف «${t['label']}»', 'تُحذف من قائمة النغمات، ويبقى الملف في المخازن.', ok: 'حذف', danger: true) || !mounted) return;
    await _run(() => widget.session.api.delete('/api/admin/sounds/tones/${t['id']}'), 'حُذفت النغمة');
  }

  void _set(Map<String, dynamic> e, String key, Object value) => setState(() {
        final id = '${e['id']}';
        final x = _draft.putIfAbsent(id, () => {});
        value == e[key] ? x.remove(key) : x[key] = value;
        if (x.isEmpty) _draft.remove(id);
      });

  Future<void> _save() async {
    if (await _run(() => widget.session.api.put('/api/admin/sounds/events', {'events': _draft}), 'حُفظت أصوات التطبيق') && mounted) setState(_draft.clear);
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) return Center(child: _error == null ? const CircularProgressIndicator() : ErrorView(_error!, onRetry: _load));
    final builtin = asMapList(d['builtin']);
    final tones = asMapList(d['tones']);
    final names = {for (final t in [...builtin, ...tones]) '${t['id']}': '${t['label']}'};
    final urls = {for (final t in tones) '${t['id']}': '${t['url']}'};
    String source(String tone) => urls[tone] ?? tone;
    final music = asMap(d['music']);
    final popups = asMapList(d['popups']);
    void discard() => setState(_draft.clear);
    const muted = TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5);

    return UnsavedScope(
      count: _draft.length,
      onDiscard: discard,
      child: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.all(14), children: [
            SectionCard(
              title: 'النغمات',
              subtitle: 'المدمجة وما ترفعه أنت',
              icon: Icons.library_music_rounded,
              children: [
                for (final t in builtin)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SoundPlayButton('${t['id']}'),
                    title: Text('${t['label']}'),
                    subtitle: const Text('مدمجة في التطبيق'),
                  ),
                for (final t in tones)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SoundPlayButton('${t['url']}'),
                    title: Text('${t['label']}'),
                    subtitle: Text((t['usedBy'] as List? ?? const []).isEmpty ? 'غير مستخدمة بعد' : (t['usedBy'] as List).join('، ')),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'خيارات',
                      enabled: !_busy && widget.session.can('sounds.tones'),
                      onSelected: (v) => v == 'rename' ? _rename(t) : _delete(t),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'rename', child: Text('تغيير الاسم')),
                        PopupMenuItem(value: 'delete', child: Text('حذف')),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                ActionButton(label: 'رفع نغمة جديدة', icon: Icons.add_rounded, onPressed: _busy ? null : _add),
                const SizedBox(height: 6),
                const Text('النغمة المرفوعة تعمل داخل التطبيق فوراً. ولإشعارات الجوال ابنِ إصداراً جديداً من «التثبيت والإصدارات ← البناء والنشر»، وحتى ذلك الحين تُعزف نغمة حراج بدلاً منها.', style: muted),
              ],
            ),
            const SizedBox(height: 10),
            SectionCard(
              title: 'أصوات داخل التطبيق',
              subtitle: 'تُسمع والتطبيق مفتوح',
              icon: Icons.volume_up_rounded,
              children: [
                for (final e in asMapList(d['events'])) ...[
                  Builder(builder: (_) {
                    final id = '${e['id']}';
                    final tone = '${_draft[id]?['tone'] ?? e['tone']}';
                    final volume = ((_draft[id]?['volume'] ?? e['volume']) as num).toDouble();
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('$id-$tone-${names.length}'),
                            isExpanded: true,
                            initialValue: names.containsKey(tone) ? tone : 'none',
                            decoration: InputDecoration(labelText: '${e['label']}'),
                            items: [
                              const DropdownMenuItem(value: 'none', child: Text('بدون صوت')),
                              for (final n in names.entries) DropdownMenuItem(value: n.key, child: Text(n.value, overflow: TextOverflow.ellipsis)),
                            ],
                            onChanged: (v) => v == null ? null : _set(e, 'tone', v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SoundPlayButton(source(tone), volume: volume),
                      ]),
                      if (tone != 'none')
                        Slider(value: volume.clamp(0, 1), divisions: 10, label: '${(volume * 100).round()}%', onChanged: (v) => _set(e, 'volume', double.parse(v.toStringAsFixed(1)))),
                    ]);
                  }),
                ],
              ],
            ),
            const SizedBox(height: 10),
            SectionCard(
              title: 'إشعارات الجوال',
              subtitle: 'تُغيَّر من «تنبيهات شاشة الجوال»',
              icon: Icons.phonelink_ring_rounded,
              children: [
                for (final c in asMapList(d['push']))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SoundPlayButton(source('${c['tone']}')),
                    title: Text('${c['label']}'),
                    subtitle: Text(c['enabled'] == false ? 'الجرس فقط، بلا صوت' : names['${c['tone']}'] ?? (c['tone'] == 'none' ? 'صامت' : 'نغمة الجهاز')),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SectionCard(title: 'الموسيقى والإشعارات المنبثقة', icon: Icons.music_note_rounded, children: [
              if ('${music['url'] ?? ''}'.isEmpty && popups.isEmpty) const Text('لا توجد ملفات صوتية مستخدمة هنا بعد.', style: muted),
              if ('${music['url'] ?? ''}'.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: SoundPlayButton('${music['url']}'),
                  title: Text('${music['name']}'.isEmpty ? 'موسيقى الخلفية' : '${music['name']}'),
                  subtitle: Text('موسيقى الخلفية • ${music['enabled'] == true ? 'تعمل' : 'متوقفة'}'),
                ),
              for (final x in popups)
                ListTile(contentPadding: EdgeInsets.zero, leading: SoundPlayButton('${x['url']}'), title: Text('${x['title']}'), subtitle: const Text('إشعار منبثق')),
            ]),
          ]),
        ),
        SaveBar(count: _draft.length, busy: _busy, onDiscard: discard, onSave: _save),
      ]),
    );
  }
}
