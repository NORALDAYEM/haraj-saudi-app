import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';

/// نسخ الإعدادات: تصديرها كنص يُحفظ أو يُرسل، واستيرادها بعد معاينة ما سيتغير.
class ControlBackupPage extends StatefulWidget {
  final AdminSession session;
  const ControlBackupPage({super.key, required this.session});

  @override
  State<ControlBackupPage> createState() => _ControlBackupPageState();
}

class _ControlBackupPageState extends State<ControlBackupPage> {
  final _input = TextEditingController();
  String _exported = '';
  Map<String, Object?>? _values;
  List<ChangeRow> _rows = const [];
  List<(String, String)> _errors = const [];
  Set<String> _bad = const {};
  Object? _rev;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    await runAction(context, widget.session, () async {
      final d = await widget.session.api.get('/api/admin/control/export');
      final out = Map.of(d)..remove('ok');
      if (mounted) setState(() => _exported = const JsonEncoder.withIndent('  ').convert(out));
    });
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _exported));
    if (mounted) showMsg(context, 'نُسخت النسخة. الصقها في ملاحظاتك أو أرسلها لنفسك لحفظها.');
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    if ((d?.text ?? '').trim().isEmpty) return showMsg(context, 'الحافظة فارغة', error: true);
    setState(() {
      _input.text = d!.text!;
      _clearPreview();
    });
  }

  void _clearPreview() {
    _values = null;
    _rows = const [];
    _errors = const [];
    _bad = const {};
  }

  /// يقرأ النص الملصق: ملف كامل من هذه الصفحة أو قائمة قيم فقط.
  Map<String, Object?>? _parse() {
    try {
      final d = jsonDecode(_input.text.trim());
      if (d is! Map) return null;
      final v = d['values'] ?? d;
      if (v is! Map || v.isEmpty) return null;
      return {for (final e in v.entries) '${e.key}': e.value};
    } on FormatException {
      return null;
    }
  }

  Future<Map<String, dynamic>> _send(Map<String, Object?> values, {required bool dryRun, Object? rev}) =>
      widget.session.api.post('/api/admin/control/import', {'dryRun': dryRun, if (rev != null) 'baseRev': rev, 'values': values});

  Future<void> _preview() async {
    final values = _parse();
    if (values == null) return showMsg(context, 'النص ليس نسخة إعدادات صحيحة. الصق النص كاملاً كما نُسخ.', error: true);
    await runAction(context, widget.session, () async {
      await ControlCatalog.load(widget.session);
      final rows = <ChangeRow>[];
      final errors = <(String, String)>[];
      final bad = <String>{};
      Object? rev;
      for (final part in splitChanges(values)) {
        final d = await _send(part, dryRun: true);
        rows.addAll(ChangeRow.fromJson(d['changes']));
        for (final e in asMapList(d['errors'])) {
          bad.add('${e['key']}');
          errors.add((ControlCatalog.fields['${e['key']}']?.label ?? '${e['key']}', '${e['error']}'));
        }
        rev = d['rev'];
      }
      if (!mounted) return;
      setState(() {
        _values = values;
        _rows = rows;
        _errors = errors;
        _bad = bad;
        _rev = rev;
      });
    });
  }

  Future<void> _apply() async {
    final values = {for (final e in _values!.entries) if (!_bad.contains(e.key)) e.key: e.value};
    if (!await confirm(context, 'تطبيق النسخة', 'سيتغير ${_rows.length} خيار في التطبيق لكل المستخدمين. يمكنك التراجع من «سجل التغييرات».', ok: 'تطبيق')) return;
    if (!mounted) return;
    final ok = await runAction(context, widget.session, () async {
      var rev = _rev;
      for (final part in splitChanges(values)) {
        final d = await _send(part, dryRun: false, rev: rev);
        rev = d['rev'];
      }
    }, success: 'تم تطبيق النسخة');
    if (!mounted) return;
    setState(() {
      if (ok) _input.clear();
      _clearPreview();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SectionCard(title: 'تصدير نسخة', subtitle: 'احتفظ بنسخة قبل أي تعديل كبير', icon: Icons.download_rounded, children: [
          const Text('تشمل الخيارات غير الحساسة فقط، ولا تحتوي مفاتيح أو كلمات مرور أو بيانات مستخدمين.', style: TextStyle(color: AdminColors.muted, height: 1.6)),
          const SizedBox(height: 10),
          ActionButton(label: 'إنشاء نسخة الآن', icon: Icons.file_download_rounded, onPressed: widget.session.can('control.export') ? _export : null),
          if (_exported.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              constraints: const BoxConstraints(maxHeight: 200),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(border: Border.all(color: AdminColors.border), borderRadius: BorderRadius.circular(10)),
              child: SingleChildScrollView(child: SelectableText(_exported, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11.5))),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: _copy, icon: const Icon(Icons.copy_rounded), label: const Text('نسخ النص')),
          ],
        ]),
        SectionCard(title: 'استيراد نسخة', subtitle: 'ترى كل ما سيتغير قبل التطبيق', icon: Icons.upload_rounded, color: AdminColors.gold, children: [
          TextField(
            controller: _input,
            minLines: 3,
            maxLines: 6,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 12),
            onChanged: (_) => setState(_clearPreview),
            decoration: const InputDecoration(labelText: 'الصق نص النسخة هنا'),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _paste, icon: const Icon(Icons.content_paste_rounded), label: const Text('لصق'))),
            const SizedBox(width: 8),
            Expanded(child: ActionButton(label: 'معاينة', icon: Icons.preview_rounded, onPressed: _input.text.trim().isEmpty ? null : _preview)),
          ]),
          if (_values != null) ...[
            const SizedBox(height: 12),
            if (_errors.isNotEmpty) ...[
              Text('${_errors.length} خيار لن يُستورد:', style: const TextStyle(color: AdminColors.danger, fontWeight: FontWeight.w800)),
              for (final e in _errors) Text('• ${e.$1}: ${e.$2}', style: const TextStyle(color: AdminColors.danger, fontSize: 12.5)),
              const SizedBox(height: 8),
            ],
            if (_rows.isEmpty)
              const Text('النسخة مطابقة للإعدادات الحالية، لا يوجد ما يتغير.', style: TextStyle(color: AdminColors.muted))
            else ...[
              Text('سيتغير ${_rows.length}:', style: const TextStyle(fontWeight: FontWeight.w800)),
              for (final r in _rows) ChangeTile(r),
              const SizedBox(height: 8),
              ActionButton(label: _errors.isEmpty ? 'تطبيق النسخة' : 'تطبيق الصحيح فقط', icon: Icons.check_rounded, onPressed: _apply),
            ],
          ],
        ]),
      ],
    );
  }
}
