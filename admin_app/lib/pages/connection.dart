import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../ui.dart';

/// رابط السيرفر داخل التطبيق (بدل صفحة الدخول): الحالة، سرعة الاستجابة، وتغيير الرابط.
class ServerConnectionPage extends StatefulWidget {
  final AdminSession session;
  const ServerConnectionPage({super.key, required this.session});

  @override
  State<ServerConnectionPage> createState() => _ServerConnectionPageState();
}

class _ServerConnectionPageState extends State<ServerConnectionPage> {
  late final TextEditingController _url = TextEditingController(text: widget.session.api.baseUrl);
  bool _testing = false;
  int? _ms;
  bool? _ok;
  String? _error;

  @override
  void initState() {
    super.initState();
    _test();
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _error = null;
    });
    final ms = await widget.session.api.warmUp();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _ms = ms;
      _ok = ms != null;
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final s = widget.session;
    String url;
    try {
      url = AdminApi.normalizeBaseUrl(_url.text);
    } on AdminApiException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    if (url == s.api.baseUrl) {
      setState(() => _error = 'هذا هو الرابط الحالي.');
      return;
    }
    // نتحقق أن الرابط الجديد يرد قبل الخروج من الجلسة الحالية.
    setState(() {
      _testing = true;
      _error = null;
    });
    final probe = AdminApi(baseUrl: url);
    final ms = await probe.warmUp();
    if (!mounted) return;
    setState(() => _testing = false);
    if (ms == null) {
      setState(() => _error = 'الرابط الجديد لا يرد. تأكد منه ثم أعد المحاولة.');
      return;
    }
    final go = await confirm(
      context,
      'تغيير السيرفر',
      'سيتم الاتصال بـ:\n$url\n\nالجلسة الحالية تخص السيرفر القديم، لذلك ستحتاج لتسجيل الدخول من جديد.',
      ok: 'تغيير وتسجيل الدخول',
    );
    if (!go) return;
    await s.changeServer(url);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final c = Theme.of(context).colorScheme.primary;
    final status = _testing
        ? ('جاري الفحص...', AdminColors.muted, Icons.hourglass_top_rounded)
        : _ok == true
            ? ('متصل • ${_ms ?? 0} ملّي ثانية', AdminColors.primary, Icons.check_circle_rounded)
            : _ok == false
                ? ('لا يرد الآن (قد يكون نائماً، أعد الفحص بعد دقيقة)', AdminColors.danger, Icons.error_rounded)
                : ('—', AdminColors.muted, Icons.help_outline_rounded);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
      children: [
        SectionCard(
          title: 'السيرفر الحالي',
          subtitle: 'كل بيانات التطبيق تأتي من هذا الرابط',
          icon: Icons.dns_rounded,
          children: [
            Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(s.api.baseUrl.isEmpty ? '—' : s.api.baseUrl,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Icon(status.$3, color: status.$2, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(status.$1, style: TextStyle(color: status.$2, fontWeight: FontWeight.w700))),
              TextButton.icon(
                onPressed: _testing ? null : _test,
                icon: const Icon(Icons.speed_rounded, size: 18),
                label: const Text('فحص'),
              ),
            ]),
          ],
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'تغيير رابط السيرفر',
          subtitle: 'يُخفى من صفحة الدخول ويُدار من هنا فقط',
          icon: Icons.edit_location_alt_rounded,
          color: AdminColors.gold,
          children: [
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'رابط السيرفر',
                hintText: 'https://your-service.onrender.com',
                prefixIcon: const Icon(Icons.link_rounded),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: _testing ? null : _save,
                icon: const Icon(Icons.save_rounded),
                label: const Text('حفظ والتحقق'),
              ),
              if (s.defaultBaseUrl.isNotEmpty && s.defaultBaseUrl != s.api.baseUrl)
                OutlinedButton.icon(
                  onPressed: _testing
                      ? null
                      : () {
                          _url.text = s.defaultBaseUrl;
                          _save();
                        },
                  icon: const Icon(Icons.restore_rounded),
                  label: const Text('الرابط الافتراضي'),
                ),
            ]),
            const SizedBox(height: 10),
            Text(
              'إن تغيّر السيرفر ولم تستطع الدخول: اضغط مطولاً على شعار التطبيق في صفحة الدخول لتعديل الرابط.',
              style: TextStyle(color: c.withValues(alpha: 0.9), fontSize: 12),
            ),
          ],
        ),
      ],
    );
  }
}
