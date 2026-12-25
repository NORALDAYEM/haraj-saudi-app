import 'dart:async';

import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';
import 'users.dart' show userName;
import 'color_picker.dart';
import 'sound_player.dart';
import 'storage.dart' show MediaField;

const popupIcons = <String, IconData>{
  'campaign': Icons.campaign_rounded,
  'celebration': Icons.celebration_rounded,
  'local_offer': Icons.local_offer_rounded,
  'info': Icons.info_rounded,
  'warning': Icons.warning_rounded,
  'new_releases': Icons.new_releases_rounded,
  'card_giftcard': Icons.card_giftcard_rounded,
  'star': Icons.star_rounded,
  'notifications': Icons.notifications_active_rounded,
  'favorite': Icons.favorite_rounded,
  'local_shipping': Icons.local_shipping_rounded,
  'sell': Icons.sell_rounded,
  'gavel': Icons.gavel_rounded,
  'work': Icons.work_rounded,
  'bolt': Icons.bolt_rounded,
  'verified': Icons.verified_rounded,
  'emoji_events': Icons.emoji_events_rounded,
  'percent': Icons.percent_rounded,
};
const _layouts = {
  'dialog': ('نافذة في الوسط', Icons.crop_square_rounded),
  'sheet': ('لوحة من الأسفل', Icons.vertical_align_bottom_rounded),
  'banner': ('شريط أعلى الشاشة', Icons.vertical_align_top_rounded),
  'fullscreen': ('ملء الشاشة', Icons.fullscreen_rounded),
  'toast': ('تنبيه صغير', Icons.chat_bubble_outline_rounded),
};
const _animations = {'fade': 'تلاشي', 'slide': 'انزلاق', 'zoom': 'تكبير', 'bounce': 'ارتداد'};
const _sounds = {
  'none': 'بدون صوت',
  'default': 'نغمة الجهاز',
  'haraj': 'نغمة حراج',
  'chime': 'رنين لطيف',
  'bell': 'جرس',
  'pop': 'فقاعة',
  'ring': 'رنين الطلبات',
  'custom': 'نغمة من المخازن',
};
const _audiences = {
  'all': 'الجميع (مسجلين وزوار)',
  'guests': 'الزوار غير المسجلين فقط',
  'users': 'المسجلون فقط',
  'country': 'دولة محددة',
  'user': 'مستخدم محدد',
  'moderators': 'المشرفون',
};
const _frequencies = {'once': 'مرة واحدة لكل جهاز', 'every_open': 'كل مرة يُفتح التطبيق', 'daily': 'مرة كل يوم'};
const _actions = {'close': 'إغلاق', 'link': 'فتح رابط', 'screen': 'فتح شاشة في التطبيق'};
const _statusLabels = {'draft': 'مسودة', 'active': 'منشور', 'paused': 'متوقف'};

Color? _hex(Object? v) {
  final s = '${v ?? ''}';
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(s)) return null;
  return Color(int.parse('FF${s.substring(1)}', radix: 16));
}

/// الإشعارات المنبثقة: إشعارات تظهر داخل التطبيق للمسجلين والزوار بتحكم كامل.
class PopupsPage extends StatefulWidget {
  final AdminSession session;
  const PopupsPage({super.key, required this.session});

  @override
  State<PopupsPage> createState() => _PopupsPageState();
}

/// تأكيد النشر يذكر العنوان والجمهور.
Future<bool> _confirmPublish(BuildContext context, String title, Map<String, dynamic> aud, {bool resend = false, bool inbox = false, String user = ''}) {
  final who = switch (aud['who']) {
    'user' => 'المستخدم ${user.isEmpty ? 'المحدد' : '«$user»'}',
    'country' => 'مستخدمو الدولة ${ltr(aud['country'])}',
    _ => _audiences[aud['who']] ?? 'الجميع',
  };
  return confirm(
    context,
    resend ? 'إعادة إظهار الإشعار؟' : 'نشر الإشعار؟',
    '${resend ? 'سيظهر' : 'يُنشر'} «${title.isEmpty ? 'بدون عنوان' : title}»${resend ? ' مرة أخرى حتى لمن أغلقه' : ''}.\nالجمهور: $who.${inbox ? '\nويُضاف إلى صفحة الإشعارات.' : ''}',
    ok: resend ? 'إعادة الإظهار' : 'نشر',
  );
}

class _PopupsPageState extends State<PopupsPage> {
  final key = GlobalKey<LoaderState>();
  final Set<String> _toggling = {};
  AdminSession get session => widget.session;

  Future<void> _toggle(Map<String, dynamic> p, bool on, VoidCallback reload) async {
    final id = '${p['id']}';
    if (_toggling.contains(id)) return;
    setState(() => _toggling.add(id));
    final sure = on
        ? await _confirmPublish(context, '${p['title'] ?? ''}', asMap(p['audience']), inbox: asMap(p['delivery'])['inbox'] == true)
        : await confirm(context, 'إيقاف الإشعار؟', 'سيتوقف ظهور «${p['title']}» للمستخدمين.', ok: 'إيقاف', danger: true);
    final ok = sure &&
        mounted &&
        await runAction(context, session, () => session.api.put('/api/admin/popups/$id', {'status': on ? 'active' : 'paused'}), success: on ? 'تم النشر' : 'تم الإيقاف');
    if (!mounted) return;
    setState(() => _toggling.remove(id));
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'popup-new',
        onPressed: () async {
          final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => PopupEditorPage(session: session)));
          if (saved == true) key.currentState?.reload();
        },
        icon: const Icon(Icons.add_alert_rounded),
        label: const Text('إشعار منبثق جديد'),
      ),
      body: Loader(
        key: key,
        session: session,
        cacheKey: () => '/api/admin/popups',
        load: () => session.api.get('/api/admin/popups'),
        builder: (context, d, reload) {
          final list = asMapList(d['popups']);
          final active = list.where((p) => p['status'] == 'active').length;
          final views = list.fold<int>(0, (s, p) => s + ((asMap(p['stats'])['views'] as num?)?.toInt() ?? 0));
          final clicks = list.fold<int>(0, (s, p) => s + ((asMap(p['stats'])['clicks'] as num?)?.toInt() ?? 0));
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 100),
            children: [
              Row(children: [
                Expanded(child: StatTile(label: 'منشورة الآن', value: '$active', icon: Icons.campaign_rounded)),
                const SizedBox(width: 8),
                Expanded(child: StatTile(label: 'مرات الظهور', value: fmtNum(views), icon: Icons.visibility_rounded, color: AdminColors.info)),
                const SizedBox(width: 8),
                Expanded(child: StatTile(label: 'الضغطات', value: fmtNum(clicks), icon: Icons.touch_app_rounded, color: AdminColors.gold)),
              ]),
              const LuxDivider(label: 'الإشعارات', icon: Icons.notifications_active_rounded),
              if (list.isEmpty) const EmptyView('لا توجد إشعارات منبثقة بعد', icon: Icons.notifications_none_rounded),
              for (final p in list) _card(context, p, reload),
            ],
          );
        },
      ),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> p, VoidCallback reload) {
    final style = asMap(p['style']);
    final aud = asMap(p['audience']);
    final st = asMap(p['stats']);
    final status = '${p['status']}';
    final color = status == 'active' ? AdminColors.primary : status == 'paused' ? AdminColors.gold : AdminColors.muted;
    final bg = _hex(style['bg']) ?? AdminColors.surface;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AdminTheme.radius),
        onTap: () async {
          final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => PopupEditorPage(session: session, popup: p)));
          if (saved == true) reload();
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AdminColors.border)),
              child: style['iconType'] == 'emoji' && '${style['emoji'] ?? ''}'.isNotEmpty
                  ? Center(child: Text('${style['emoji']}', style: const TextStyle(fontSize: 26)))
                  : Icon(popupIcons[style['icon']] ?? Icons.campaign_rounded, color: _hex(style['accent']) ?? Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${p['title']}'.isEmpty ? '(بدون عنوان)' : '${p['title']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
                  Pill(_statusLabels[status] ?? status, color: color),
                ]),
                Text('${p['body']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
                const SizedBox(height: 4),
                Wrap(spacing: 10, children: [
                  _meta(_layouts[style['layout']]?.$2 ?? Icons.crop_square_rounded, _layouts[style['layout']]?.$1 ?? ''),
                  _meta(Icons.groups_rounded, _audiences[aud['who']] ?? ''),
                  _meta(Icons.visibility_rounded, '${st['views'] ?? 0}'),
                  _meta(Icons.touch_app_rounded, '${st['clicks'] ?? 0}'),
                ]),
              ]),
            ),
            Switch(
              value: status == 'active',
              onChanged: _toggling.contains('${p['id']}') ? null : (v) => _toggle(p, v, reload),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _meta(IconData i, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(i, size: 13, color: AdminColors.muted),
        const SizedBox(width: 3),
        Flexible(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AdminColors.muted, fontSize: 11.5))),
      ]);
}

/// محرر الإشعار المنبثق: أقسام فرعية (المحتوى، الشكل، الأيقونة، النغمة، الأزرار، الجمهور والتوقيت) مع معاينة حية.
class PopupEditorPage extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic>? popup;
  const PopupEditorPage({super.key, required this.session, this.popup});

  @override
  State<PopupEditorPage> createState() => _PopupEditorPageState();
}

class _PopupEditorPageState extends State<PopupEditorPage> {
  late final Map<String, dynamic> _p = _init();
  late final _title = TextEditingController(text: '${_p['title'] ?? ''}');
  late final _body = TextEditingController(text: '${_p['body'] ?? ''}');
  late final _emoji = TextEditingController(text: '${_style['emoji'] ?? ''}');
  late final _country = TextEditingController(text: '${_aud['country'] ?? ''}');
  Map<String, dynamic>? _user;
  bool _busy = false;
  int _tab = 0;

  Map<String, dynamic> get _style => _p['style'] as Map<String, dynamic>;
  Map<String, dynamic> get _sound => _p['sound'] as Map<String, dynamic>;
  Map<String, dynamic> get _aud => _p['audience'] as Map<String, dynamic>;
  Map<String, dynamic> get _sch => _p['schedule'] as Map<String, dynamic>;
  Map<String, dynamic> get _del => _p['delivery'] as Map<String, dynamic>;
  List<Map<String, dynamic>> get _buttons => (_p['buttons'] as List).cast<Map<String, dynamic>>();

  Map<String, dynamic> _init() {
    final src = widget.popup ?? const {};
    Map<String, dynamic> m(String k, Map<String, dynamic> def) => {...def, ...asMap(src[k])};
    return {
      'title': src['title'] ?? '',
      'body': src['body'] ?? '',
      'status': src['status'] ?? 'draft',
      'style': m('style', {'layout': 'dialog', 'animation': 'zoom', 'bg': '', 'fg': '', 'accent': '', 'radius': 22, 'blur': false, 'iconType': 'icon', 'icon': 'campaign', 'emoji': '', 'iconUrl': '', 'imageUrl': '', 'imageFit': 'cover', 'dismissible': true, 'autoCloseSec': 0}),
      'sound': m('sound', {'type': 'default', 'url': '', 'volume': 0.8, 'vibrate': false}),
      'buttons': [for (final b in asMapList(src['buttons'])) Map<String, dynamic>.from(b)],
      'audience': m('audience', {'who': 'all', 'country': '', 'userId': ''}),
      'schedule': m('schedule', {'startAt': '', 'endAt': '', 'frequency': 'once', 'delaySec': 1, 'priority': 5}),
      'delivery': m('delivery', {'inbox': false, 'tray': false}),
    };
  }

  @override
  void initState() {
    super.initState();
    if ('${_aud['userId']}'.isNotEmpty) unawaited(_loadUser('${_aud['userId']}'));
  }

  /// اسم المستخدم المستهدف المحفوظ، بدل عرض معرّفه.
  Future<void> _loadUser(String id) async {
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/users/lookup?q=${Uri.encodeQueryComponent(id)}'));
      final u = asMapList(d['users']).where((x) => x['userId'] == id).firstOrNull;
      if (mounted && u != null && _user == null) setState(() => _user = u);
    } catch (_) {
      // الاسم للعرض فقط؛ يبقى المعرّف المحفوظ ظاهراً.
    }
  }

  /// صندوق الجميع يحتاج صلاحية البث؛ السيرفر يرفض بدونها.
  bool get _inboxLocked => const ['all', 'users', 'country'].contains(_aud['who']) && !widget.session.can('notifications.broadcast');

  @override
  void dispose() {
    for (final c in [_title, _body, _emoji, _country]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save({String? status, bool resend = false}) async {
    if (_busy) return;
    final country = _country.text.trim().toUpperCase();
    if (_title.text.trim().isEmpty && _body.text.trim().isEmpty) return showMsg(context, 'اكتب عنوان الإشعار أو نصه', error: true);
    if (_aud['who'] == 'country' && !RegExp(r'^[A-Z]{2}$').hasMatch(country)) return showMsg(context, 'اكتب رمز الدولة من حرفين، مثل SA', error: true);
    if (_aud['who'] == 'user' && '${_aud['userId'] ?? ''}'.isEmpty) return showMsg(context, 'اختر المستخدم المستهدف', error: true);
    final inbox = _del['inbox'] == true && !_inboxLocked;
    if (status == 'active' || resend) {
      final sure = await _confirmPublish(context, _title.text.trim(), {..._aud, 'country': country},
          resend: resend, inbox: inbox, user: _user == null ? '' : userName(_user!));
      if (!sure || !mounted) return;
    }
    final body = {
      ..._p,
      'title': _title.text.trim(),
      'body': _body.text.trim(),
      if (status != null) 'status': status,
      'style': {..._style, 'emoji': _emoji.text.trim()},
      'audience': {..._aud, 'country': country},
      'delivery': {..._del, 'inbox': inbox},
      if (resend) 'resend': true,
    };
    setState(() => _busy = true);
    final id = widget.popup?['id'];
    final ok = await runAction(
      context,
      widget.session,
      () => id == null ? widget.session.api.post('/api/admin/popups', body) : widget.session.api.put('/api/admin/popups/$id', body),
      success: status == 'active' ? 'تم النشر للمستخدمين' : resend ? 'سيظهر الإشعار مرة أخرى' : 'تم الحفظ',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final id = widget.popup?['id'];
    if (id == null) return;
    if (!await confirm(context, 'حذف «${_title.text}»؟', 'سيختفي من كل الأجهزة وتُحذف إحصائياته.', danger: true, ok: 'حذف')) return;
    if (!mounted || _busy) return;
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.delete('/api/admin/popups/$id'), success: 'حُذف');
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  Widget _colorRow(String label, String key) {
    final c = _hex(_style[key]);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(c == null ? 'تلقائي (من ثيم التطبيق)' : '${_style[key]}'),
      leading: CircleAvatar(backgroundColor: c ?? AdminColors.surface, child: c == null ? const Icon(Icons.auto_awesome_rounded, size: 16) : null),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (c != null) IconButton(tooltip: 'إعادة للون التلقائي', onPressed: () => setState(() => _style[key] = ''), icon: const Icon(Icons.close_rounded)),
        TextButton(
          onPressed: () async {
            final picked = await showAdminColorPicker(context, initial: '${_style[key] ?? ''}', title: label);
            if (picked != null) setState(() => _style[key] = picked);
          },
          child: const Text('اختيار'),
        ),
      ]),
    );
  }

  Future<void> _pickDate(String key) async {
    final cur = DateTime.tryParse('${_sch[key] ?? ''}')?.toLocal() ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 365)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
    if (!mounted) return;
    final dt = DateTime(d.year, d.month, d.day, t?.hour ?? 0, t?.minute ?? 0);
    setState(() => _sch[key] = dt.toUtc().toIso8601String());
  }

  List<Widget> _content() => [
        TextField(controller: _title, maxLength: 80, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'العنوان')),
        TextField(controller: _body, maxLength: 600, minLines: 3, maxLines: 6, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'النص', alignLabelWithHint: true)),
        MediaField(session: widget.session, label: 'صورة كبيرة (اختياري)', value: '${_style['imageUrl'] ?? ''}', onChanged: (v) => setState(() => _style['imageUrl'] = v)),
        if ('${_style['imageUrl']}'.isNotEmpty)
          Wrap(spacing: 8, children: [
            for (final e in const {'cover': 'ملء المساحة', 'contain': 'كاملة بدون قص'}.entries)
              ChoiceChip(label: Text(e.value), selected: _style['imageFit'] == e.key, onSelected: (_) => setState(() => _style['imageFit'] = e.key)),
          ]),
      ];

  List<Widget> _shape() => [
        const Text('شكل الظهور', style: TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in _layouts.entries)
            ChoiceChip(avatar: Icon(e.value.$2, size: 17), label: Text(e.value.$1), selected: _style['layout'] == e.key, onSelected: (_) => setState(() => _style['layout'] = e.key)),
        ]),
        const LuxDivider(label: 'الحركة', icon: Icons.animation_rounded),
        Wrap(spacing: 8, children: [
          for (final e in _animations.entries)
            ChoiceChip(label: Text(e.value), selected: _style['animation'] == e.key, onSelected: (_) => setState(() => _style['animation'] = e.key)),
        ]),
        const LuxDivider(label: 'الألوان', icon: Icons.palette_rounded),
        _colorRow('لون الخلفية', 'bg'),
        _colorRow('لون النص', 'fg'),
        _colorRow('لون الأزرار والأيقونة', 'accent'),
        const LuxDivider(label: 'التفاصيل', icon: Icons.tune_rounded),
        Text('استدارة الزوايا: ${(_style['radius'] as num).round()}'),
        Slider(value: (_style['radius'] as num).toDouble().clamp(0, 40), min: 0, max: 40, divisions: 40, onChanged: (v) => setState(() => _style['radius'] = v.round())),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _style['blur'] == true, onChanged: (v) => setState(() => _style['blur'] = v), title: const Text('تمويه الخلفية خلف الإشعار')),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _style['dismissible'] != false, onChanged: (v) => setState(() => _style['dismissible'] = v), title: const Text('يمكن إغلاقه بالضغط خارجه')),
        Text('إغلاق تلقائي بعد: ${(_style['autoCloseSec'] as num).round() == 0 ? 'لا' : '${(_style['autoCloseSec'] as num).round()} ثانية'}'),
        Slider(value: (_style['autoCloseSec'] as num).toDouble().clamp(0, 60), min: 0, max: 60, divisions: 60, onChanged: (v) => setState(() => _style['autoCloseSec'] = v.round())),
      ];

  List<Widget> _icon() => [
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final e in const {
            'icon': ('أيقونة', Icons.emoji_symbols_rounded),
            'emoji': ('إيموجي', Icons.emoji_emotions_rounded),
            'image': ('صورة', Icons.image_rounded),
            'none': ('بدون', Icons.block_rounded),
          }.entries)
            ChoiceChip(
              avatar: Icon(e.value.$2, size: 17),
              label: Text(e.value.$1),
              selected: _style['iconType'] == e.key,
              onSelected: (_) => setState(() => _style['iconType'] = e.key),
            ),
        ]),
        const SizedBox(height: 12),
        if (_style['iconType'] == 'icon')
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in popupIcons.entries)
              InkWell(
                onTap: () => setState(() => _style['icon'] = e.key),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: _style['icon'] == e.key ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.25) : AdminColors.surface,
                    border: Border.all(color: _style['icon'] == e.key ? Theme.of(context).colorScheme.primary : AdminColors.border),
                  ),
                  child: Icon(e.value),
                ),
              ),
          ]),
        if (_style['iconType'] == 'emoji') TextField(controller: _emoji, maxLength: 8, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'الإيموجي', hintText: '🎉')),
        if (_style['iconType'] == 'image')
          MediaField(session: widget.session, label: 'صورة الأيقونة', square: true, value: '${_style['iconUrl'] ?? ''}', onChanged: (v) => setState(() => _style['iconUrl'] = v)),
      ];

  List<Widget> _soundTab() => [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in _sounds.entries)
            ChoiceChip(
              avatar: Icon(e.key == 'none' ? Icons.volume_off_rounded : Icons.music_note_rounded, size: 16),
              label: Text(e.value),
              selected: _sound['type'] == e.key,
              onSelected: (_) => setState(() => _sound['type'] = e.key),
            ),
        ]),
        if (_sound['type'] == 'custom')
          MediaField(session: widget.session, kind: 'audio', label: 'ملف النغمة (MP3/M4A)', value: '${_sound['url'] ?? ''}', onChanged: (v) => setState(() => _sound['url'] = v)),
        if (_sound['type'] != 'none' && _sound['type'] != 'default')
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SoundPlayButton(_sound['type'] == 'custom' ? '${_sound['url'] ?? ''}' : '${_sound['type']}', volume: (_sound['volume'] as num).toDouble()),
          ),
        const SizedBox(height: 8),
        Text('مستوى الصوت: ${((_sound['volume'] as num) * 100).round()}%'),
        Slider(value: (_sound['volume'] as num).toDouble().clamp(0, 1), onChanged: (v) => setState(() => _sound['volume'] = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _sound['vibrate'] == true, onChanged: (v) => setState(() => _sound['vibrate'] = v), title: const Text('اهتزاز مع الإشعار')),
        const SizedBox(height: 6),
        const Text('نغمة «من المخازن» تُشغَّل داخل التطبيق عند ظهور الإشعار. نغمات النظام (الجهاز/حراج) تُستخدم أيضاً لإشعار الشريط العلوي.',
            style: TextStyle(color: AdminColors.muted, fontSize: 12)),
      ];

  List<Widget> _buttonsTab() => [
        for (var i = 0; i < _buttons.length; i++)
          Card(
            key: ObjectKey(_buttons[i]),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(children: [
                Row(children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: '${_buttons[i]['text'] ?? ''}',
                      decoration: InputDecoration(labelText: 'نص الزر ${i + 1}'),
                      onChanged: (v) => setState(() => _buttons[i]['text'] = v),
                    ),
                  ),
                  IconButton(tooltip: 'حذف الزر', onPressed: () => setState(() => _buttons.removeAt(i)), icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger)),
                ]),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _actions.containsKey(_buttons[i]['action']) ? '${_buttons[i]['action']}' : 'close',
                  decoration: const InputDecoration(labelText: 'عند الضغط'),
                  items: [for (final e in _actions.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() {
                    _buttons[i]['action'] = v ?? 'close';
                    _buttons[i]['value'] = v == 'screen' ? 'home' : '';
                  }),
                ),
                if (_buttons[i]['action'] == 'link') ...[
                  const SizedBox(height: 8),
                  TextFormField(
                    initialValue: '${_buttons[i]['value'] ?? ''}',
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'الرابط', hintText: 'https://'),
                    onChanged: (v) => _buttons[i]['value'] = v.trim(),
                  ),
                ],
                if (_buttons[i]['action'] == 'screen') ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                  isExpanded: true,
                    initialValue: appScreens.containsKey(_buttons[i]['value']) ? '${_buttons[i]['value']}' : 'home',
                    decoration: const InputDecoration(labelText: 'الشاشة'),
                    items: [for (final e in appScreens.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
                    onChanged: (v) => setState(() => _buttons[i]['value'] = v ?? 'home'),
                  ),
                ],
              ]),
            ),
          ),
        if (_buttons.length < 2)
          OutlinedButton.icon(
            onPressed: () => setState(() => _buttons.add({'text': _buttons.isEmpty ? 'عرض التفاصيل' : 'إغلاق', 'action': _buttons.isEmpty ? 'screen' : 'close', 'value': _buttons.isEmpty ? 'home' : ''})),
            icon: const Icon(Icons.add_rounded),
            label: const Text('إضافة زر'),
          ),
      ];

  List<Widget> _audienceTab() => [
        for (final e in _audiences.entries)
          RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            value: e.key,
            groupValue: '${_aud['who']}',
            onChanged: (v) => setState(() => _aud['who'] = v ?? 'all'),
            title: Text(e.value),
          ),
        if (_aud['who'] == 'country') TextField(controller: _country, maxLength: 2, decoration: const InputDecoration(labelText: 'رمز الدولة', hintText: 'SA أو AE أو KW...')),
        if (_aud['who'] == 'user') ...[
          if (_user != null || '${_aud['userId'] ?? ''}'.isNotEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_rounded, color: AdminColors.primary),
                title: Text(_user == null ? 'مستخدم محفوظ' : userName(_user!), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Align(alignment: AlignmentDirectional.centerStart, child: _user == null ? Text(ltr(_aud['userId'])) : PhoneText(_user!['phone'])),
                trailing: IconButton(
                  tooltip: 'تغيير المستخدم',
                  onPressed: () => setState(() {
                    _user = null;
                    _aud['userId'] = '';
                  }),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            )
          else
            UserPickerField(
              session: widget.session,
              label: 'المستخدم المستهدف',
              onSelected: (u) {
                if (u == null) return;
                setState(() {
                  _user = u;
                  _aud['userId'] = '${u['userId']}';
                });
              },
            ),
        ],
        const LuxDivider(label: 'التوقيت', icon: Icons.schedule_rounded),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.play_circle_outline_rounded),
          title: const Text('يبدأ الظهور'),
          subtitle: Text('${_sch['startAt']}'.isEmpty ? 'فوراً عند النشر' : fmtDate(_sch['startAt'])),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if ('${_sch['startAt']}'.isNotEmpty) IconButton(tooltip: 'إلغاء موعد البدء', onPressed: () => setState(() => _sch['startAt'] = ''), icon: const Icon(Icons.close_rounded)),
            TextButton(onPressed: () => _pickDate('startAt'), child: const Text('تحديد')),
          ]),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.stop_circle_outlined),
          title: const Text('ينتهي الظهور'),
          subtitle: Text('${_sch['endAt']}'.isEmpty ? 'بدون انتهاء' : fmtDate(_sch['endAt'])),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if ('${_sch['endAt']}'.isNotEmpty) IconButton(tooltip: 'إلغاء موعد الانتهاء', onPressed: () => setState(() => _sch['endAt'] = ''), icon: const Icon(Icons.close_rounded)),
            TextButton(onPressed: () => _pickDate('endAt'), child: const Text('تحديد')),
          ]),
        ),
        DropdownButtonFormField<String>(
                  isExpanded: true,
          initialValue: _frequencies.containsKey(_sch['frequency']) ? '${_sch['frequency']}' : 'once',
          decoration: const InputDecoration(labelText: 'تكرار الظهور'),
          items: [for (final e in _frequencies.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => _sch['frequency'] = v ?? 'once'),
        ),
        const SizedBox(height: 8),
        Text('يظهر بعد فتح التطبيق بـ ${(_sch['delaySec'] as num).round()} ثانية'),
        Slider(value: (_sch['delaySec'] as num).toDouble().clamp(0, 120), min: 0, max: 120, divisions: 120, onChanged: (v) => setState(() => _sch['delaySec'] = v.round())),
        Text('الأولوية: ${(_sch['priority'] as num).round()} (الأعلى يظهر أولاً)'),
        Slider(value: (_sch['priority'] as num).toDouble().clamp(0, 10), min: 0, max: 10, divisions: 10, onChanged: (v) => setState(() => _sch['priority'] = v.round())),
        const LuxDivider(label: 'طريقة الوصول', icon: Icons.send_rounded),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _del['tray'] == true,
          onChanged: (v) => setState(() => _del['tray'] = v),
          title: const Text('إشعار في شريط الجوال أيضاً'),
          subtitle: const Text('يظهر في الشريط العلوي للجهاز مع النغمة، حتى للزوار'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _del['inbox'] == true && !_inboxLocked,
          onChanged: _inboxLocked ? null : (v) => setState(() => _del['inbox'] = v),
          title: const Text('إضافته لصفحة «الإشعارات» للمسجلين'),
          subtitle: _inboxLocked ? const Text('للجميع يحتاج صلاحية «إرسال إشعار لكل المستخدمين»') : null,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final tabs = <(String, IconData, List<Widget> Function())>[
      ('المحتوى', Icons.short_text_rounded, _content),
      ('الشكل', Icons.dashboard_customize_rounded, _shape),
      ('الأيقونة', Icons.emoji_symbols_rounded, _icon),
      ('النغمة', Icons.music_note_rounded, _soundTab),
      ('الأزرار', Icons.smart_button_rounded, _buttonsTab),
      ('الجمهور والتوقيت', Icons.groups_rounded, _audienceTab),
    ];
    final wide = MediaQuery.of(context).size.width >= 900;
    final published = widget.popup?['status'] == 'active';
    final preview = PopupPreview(
      title: _title.text,
      body: _body.text,
      style: {..._style, 'emoji': _emoji.text},
      buttons: _buttons,
    );
    final editor = ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 120),
      children: [
        if (!wide) ...[SizedBox(height: 260, child: preview), const SizedBox(height: 8)],
        ...tabs[_tab].$3(),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.popup == null ? 'إشعار منبثق جديد' : 'تعديل الإشعار المنبثق'),
        actions: [if (widget.popup != null && widget.session.can('popups.delete')) IconButton(tooltip: 'حذف الإشعار', onPressed: _busy ? null : _delete, icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger))],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(54),
          child: SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      avatar: Icon(tabs[i].$2, size: 16, color: _tab == i ? Colors.white : null),
                      label: Text(tabs[i].$1),
                      selected: _tab == i,
                      showCheckmark: false,
                      selectedColor: Theme.of(context).colorScheme.primary,
                      labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _tab == i ? Colors.white : AdminColors.ink),
                      onSelected: (_) => setState(() => _tab = i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (published)
              TextButton.icon(
                onPressed: _busy ? null : () => _save(resend: true),
                icon: const Icon(Icons.replay_rounded),
                label: const Text('حفظ وإعادة الإظهار'),
              ),
            Row(children: [
              // المنشور يُحفظ مكانه؛ زر النشر للمسودة والمتوقف فقط.
              Expanded(
                child: published
                    ? FilledButton.icon(onPressed: _busy ? null : _save, icon: const Icon(Icons.save_rounded), label: const Text('حفظ التعديلات'))
                    : OutlinedButton(onPressed: _busy ? null : () => _save(status: widget.popup == null ? 'draft' : null), child: const Text('حفظ')),
              ),
              if (!published) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : () => _save(status: 'active'),
                    icon: const Icon(Icons.send_rounded),
                    label: const Text('نشر الآن'),
                  ),
                ),
              ],
            ]),
          ]),
        ),
      ),
      body: wide ? Row(children: [Expanded(child: editor), SizedBox(width: 380, child: Padding(padding: const EdgeInsets.all(16), child: preview))]) : editor,
    );
  }
}

/// معاينة تقريبية لشكل الإشعار على شاشة الجوال.
class PopupPreview extends StatelessWidget {
  final String title;
  final String body;
  final Map<String, dynamic> style;
  final List<Map<String, dynamic>> buttons;
  const PopupPreview({super.key, required this.title, required this.body, required this.style, required this.buttons});

  @override
  Widget build(BuildContext context) {
    final accent = _hex(style['accent']) ?? Theme.of(context).colorScheme.primary;
    final bg = _hex(style['bg']) ?? Colors.white;
    final fg = _hex(style['fg']) ?? (bg.computeLuminance() > 0.5 ? const Color(0xFF111827) : Colors.white);
    final r = (style['radius'] as num?)?.toDouble() ?? 22;
    final layout = '${style['layout']}';
    Widget icon() {
      switch ('${style['iconType']}') {
        case 'emoji':
          return Text('${style['emoji'] ?? ''}'.isEmpty ? '🎉' : '${style['emoji']}', style: const TextStyle(fontSize: 30));
        case 'image':
          return '${style['iconUrl'] ?? ''}'.isEmpty
              ? Icon(Icons.image_rounded, color: accent, size: 32)
              : ClipRRect(borderRadius: BorderRadius.circular(10), child: NetImage('${style['iconUrl']}', width: 44, height: 44));
        case 'none':
          return const SizedBox.shrink();
        default:
          return Icon(popupIcons[style['icon']] ?? Icons.campaign_rounded, color: accent, size: 32);
      }
    }

    final card = Container(
      margin: EdgeInsets.all(layout == 'fullscreen' ? 0 : 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(layout == 'fullscreen' ? 0 : r), boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 12)]),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if ('${style['imageUrl'] ?? ''}'.isNotEmpty && layout != 'toast' && layout != 'banner')
          ClipRRect(
            borderRadius: BorderRadius.circular(r * 0.6),
            child: NetImage('${style['imageUrl']}', height: 70, width: double.infinity, fit: style['imageFit'] == 'contain' ? BoxFit.contain : BoxFit.cover),
          ),
        Row(children: [
          icon(),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title.isEmpty ? 'عنوان الإشعار' : title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 13)),
              if (layout != 'toast') Text(body.isEmpty ? 'نص الإشعار يظهر هنا' : body, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg.withValues(alpha: 0.75), fontSize: 11)),
            ]),
          ),
        ]),
        if (buttons.isNotEmpty && layout != 'toast') ...[
          const SizedBox(height: 6),
          Row(children: [
            for (var i = 0; i < buttons.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: i == 0 ? accent : Colors.transparent, border: Border.all(color: accent), borderRadius: BorderRadius.circular(r * 0.5)),
                    child: Text('${buttons[i]['text']}', style: TextStyle(color: i == 0 ? Colors.white : accent, fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
          ]),
        ],
      ]),
    );
    final align = switch (layout) {
      'banner' => Alignment.topCenter,
      'sheet' || 'toast' => Alignment.bottomCenter,
      _ => Alignment.center,
    };
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AdminColors.border, width: 3),
        color: style['blur'] == true ? Colors.black54 : const Color(0xFF1F2937),
      ),
      clipBehavior: Clip.antiAlias,
      child: Align(alignment: align, child: layout == 'fullscreen' ? SizedBox.expand(child: Center(child: card)) : card),
    );
  }
}
