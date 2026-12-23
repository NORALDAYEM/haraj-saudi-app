import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';
import 'settings.dart' show GeoPage;
import 'storage.dart' show MediaField;
import 'users.dart' show flagOf;

/// الدول وعلمها وترتيبها، ثم مناطق كل دولة ومدنها وأحياؤها.
class CountriesPage extends StatefulWidget {
  final AdminSession session;
  const CountriesPage({super.key, required this.session});

  @override
  State<CountriesPage> createState() => _CountriesPageState();
}

class _CountriesPageState extends State<CountriesPage> {
  static const _path = '/api/admin/control/content/countries';
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>>? _draft;
  String? _error;
  bool _busy = false;

  List<Map<String, dynamic>> get _saved => asMapList(_data!['items']);
  List<Map<String, dynamic>> get _items => _draft ?? _saved;
  Map<String, Map<String, dynamic>> get _all => {for (final c in asMapList(_data!['all'])) '${c['iso']}': c};
  static String _sig(List<Map<String, dynamic>> l) => l.map((c) => '${c['id']}|${c['label']}|${c['imageUrl']}|${c['active'] != false}').join('\n');
  int get _count {
    if (_draft == null) return 0;
    final a = _sig(_saved).split('\n').toSet();
    final b = _sig(_items).split('\n').toSet();
    final n = a.union(b).difference(a.intersection(b)).length;
    return n > 0 ? n : (_sig(_saved) == _sig(_items) ? 0 : 1);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await widget.session.guard(() => widget.session.api.get(_path));
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  void _change(void Function(List<Map<String, dynamic>> l) edit) {
    final l = [for (final i in _items) Map<String, dynamic>.of(i)];
    edit(l);
    setState(() => _draft = l);
  }

  Future<void> _save() async {
    String line(List<Map<String, dynamic>> l) => l.isEmpty ? 'لا يوجد' : l.map((i) => '${i['label']}${i['active'] == false ? ' (موقوفة)' : ''}').join('، ');
    final note = await showChangeSummary(context, [ChangeRow('الدول', line(_saved), line(_items))]);
    if (note == null || !mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.put(_path, {'items': _items, 'note': note}), success: 'حُفظت الدول، وتظهر للمستخدمين خلال دقائق');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _draft = null;
    });
    if (ok) await _load();
  }

  Future<void> _add() async {
    final used = {for (final i in _items) '${i['id']}'};
    final c = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _CountrySearch(list: [for (final c in _all.values) if (!used.contains('${c['iso']}')) c]),
    );
    if (c == null || !mounted) return;
    final item = <String, dynamic>{'id': '${c['iso']}', 'label': '${c['name']}', 'imageUrl': '', 'active': true};
    _change((l) => l.add(item));
    await _edit(item);
  }

  Future<void> _edit(Map<String, dynamic> it) async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _CountryForm(session: widget.session, item: it),
    );
    if (r != null && mounted) _change((l) => l.firstWhere((x) => x['id'] == it['id']).addAll(r));
  }

  void _openGeo(Map<String, dynamic> it) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text('مدن وأحياء ${it['label']}')),
            body: GeoPage(session: widget.session, country: '${it['id']}', name: '${it['label']}'),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_data == null) return Center(child: _error == null ? const CircularProgressIndicator() : ErrorView(_error!, onRetry: _load));
    final items = _items;
    void discard() => setState(() => _draft = null);
    return UnsavedScope(
      count: _count,
      onDiscard: discard,
      child: Column(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Text(
            'الدول المضافة تظهر أولاً في التسجيل والعناوين بالاسم والعلم اللذين تختارهما. اضغط «المدن» لإضافة المناطق والمدن والأحياء. ولقصر التسجيل على هذه الدول فعّل «التسجيل من الدول المضافة فقط» من مركز التحكم.',
            style: TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5),
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
            buildDefaultDragHandles: false,
            itemCount: items.length,
            onReorder: (a, b) => _change((l) => l.insert(b > a ? b - 1 : b, l.removeAt(a))),
            header: items.isEmpty ? const Padding(padding: EdgeInsets.all(24), child: Text('لم تضف دولاً بعد، فتظهر للمستخدم القائمة الأصلية.', textAlign: TextAlign.center, style: TextStyle(color: AdminColors.muted))) : null,
            footer: Padding(padding: const EdgeInsets.only(top: 8), child: FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add_rounded), label: const Text('إضافة دولة'))),
            itemBuilder: (_, i) {
              final it = items[i];
              final image = '${it['imageUrl'] ?? ''}';
              return Card(
                key: ValueKey('c-${it['id']}'),
                child: Column(children: [
                  ListTile(
                    onTap: () => _edit(it),
                    contentPadding: const EdgeInsetsDirectional.only(start: 4, end: 8),
                    leading: Row(mainAxisSize: MainAxisSize.min, children: [
                      ReorderableDragStartListener(index: i, child: const Tooltip(message: 'اسحب لتغيير الترتيب', child: SizedBox(width: 40, height: 48, child: Icon(Icons.drag_indicator_rounded, color: AdminColors.muted)))),
                      SizedBox(width: 38, child: Center(child: image.isEmpty ? Text(flagOf(it['id']), style: const TextStyle(fontSize: 24)) : ClipRRect(borderRadius: BorderRadius.circular(4), child: NetImage(image, width: 36, height: 26)))),
                    ]),
                    title: Text('${it['label']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(ltr('${it['id']} +${_all['${it['id']}']?['dial'] ?? ''}')),
                    trailing: Switch(value: it['active'] != false, onChanged: (v) => _change((l) => l[i]['active'] = v)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                    child: OverflowBar(alignment: MainAxisAlignment.end, children: [
                      TextButton.icon(onPressed: () => _openGeo(it), icon: const Icon(Icons.location_city_rounded, size: 18), label: const Text('المدن والأحياء')),
                      IconButton(tooltip: 'إزالة من القائمة', onPressed: () => _change((l) => l.removeAt(i)), icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger)),
                    ]),
                  ),
                ]),
              );
            },
          ),
        ),
        SaveBar(count: _count, busy: _busy, onDiscard: discard, onSave: _save),
      ]),
    );
  }
}

class _CountryForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> item;
  const _CountryForm({required this.session, required this.item});

  @override
  State<_CountryForm> createState() => _CountryFormState();
}

class _CountryFormState extends State<_CountryForm> {
  late final _name = TextEditingController(text: '${widget.item['label'] ?? ''}');
  late String _image = '${widget.item['imageUrl'] ?? ''}';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('${flagOf(widget.item['id'])} ${widget.item['label']}', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'اسم الدولة في التطبيق')),
          MediaField(session: widget.session, label: 'صورة العلم (اختياري)', help: 'بدون صورة يظهر رمز العلم', value: _image, onChanged: (v) => setState(() => _image = v)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              if (_name.text.trim().length < 2) return showMsg(context, 'اكتب اسم الدولة', error: true);
              Navigator.pop(context, {'label': _name.text.trim(), 'imageUrl': _image});
            },
            child: const Text('تم'),
          ),
        ]),
      );
}

class _CountrySearch extends StatefulWidget {
  final List<Map<String, dynamic>> list;
  const _CountrySearch({required this.list});

  @override
  State<_CountrySearch> createState() => _CountrySearchState();
}

class _CountrySearchState extends State<_CountrySearch> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final found = [for (final c in widget.list) if (matchesArabic('${c['name']} ${c['iso']} ${c['dial'] ?? ''}', _q)) c];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'اسم الدولة أو مفتاحها'), onChanged: (v) => setState(() => _q = v)),
        ),
        Expanded(
          child: found.isEmpty
              ? const EmptyView('لا توجد دولة بهذا الاسم', icon: Icons.public_off_rounded)
              : ListView.builder(
                  itemCount: found.length,
                  itemBuilder: (_, i) => ListTile(
                    leading: Text(flagOf(found[i]['iso']), style: const TextStyle(fontSize: 24)),
                    title: Text('${found[i]['name']}'),
                    onTap: () => Navigator.pop(context, found[i]),
                  ),
                ),
        ),
      ]),
    );
  }
}
