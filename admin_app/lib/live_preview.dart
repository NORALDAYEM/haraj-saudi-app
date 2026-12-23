import 'dart:convert';

import 'package:flutter/material.dart';

import 'api.dart';
import 'session.dart';
import 'ui.dart';

/// معاينة حقيقية: واجهات تطبيق المستخدمين نفسها بالإعدادات المحفوظة وفوقها المسودة قبل حفظها.
class LivePreview extends StatefulWidget {
  final AdminSession session;
  /// العنصر الذي يُعدَّل: يحدد الشاشة ويُحاط بإطار.
  final String focus;
  /// يضع المسودة فوق نسخة من إعدادات التطبيق.
  final void Function(Map<String, dynamic> config) patch;
  /// يزيد بعد كل حفظ، فتُقرأ الإعدادات المحفوظة من جديد.
  final int revision;
  const LivePreview({super.key, required this.session, required this.focus, required this.patch, this.revision = 0});

  /// يسجّلها تطبيق المستخدمين، فلا تُكتب نسخة مرسومة من واجهاته هنا.
  static Widget Function(Map<String, dynamic> config, String focus)? builder;

  @override
  State<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<LivePreview> {
  Map<String, dynamic>? _base;
  Map<String, dynamic>? _shown;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (LivePreview.builder != null) _load();
  }

  @override
  void didUpdateWidget(LivePreview old) {
    super.didUpdateWidget(old);
    if (old.revision == widget.revision || LivePreview.builder == null) return;
    // حُفظت المسودة وفرغت: يبقى آخر ما عُرض حتى يصل المحفوظ، فلا ترمش المعاينة.
    _base = _shown ?? _base;
    _load();
  }

  Future<void> _load() async {
    _error = null;
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/preview'));
      if (mounted) setState(() => _base = d);
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final build = LivePreview.builder;
    final base = _base;
    Widget body;
    if (build == null) {
      body = const Padding(padding: EdgeInsets.all(20), child: Text('المعاينة متاحة في تطبيق الإدارة المنشور.', textAlign: TextAlign.center));
    } else if (_error != null) {
      body = ErrorView(_error!, onRetry: () {
        setState(() => _base = null);
        _load();
      });
    } else if (base == null) {
      body = const CircularProgressIndicator();
    } else {
      final config = jsonDecode(jsonEncode(base)) as Map<String, dynamic>;
      widget.patch(config);
      _shown = config;
      body = Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1220),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: AdminColors.border),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 18, offset: Offset(0, 8))],
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(24), child: RepaintBoundary(child: build(config, widget.focus))),
      );
    }
    return Center(child: body);
  }
}

/// بطاقة «المعاينة الحية» القابلة للطي فوق المحرر على الجوال.
class PreviewCard extends StatefulWidget {
  final Widget preview;
  final bool open;
  const PreviewCard({super.key, required this.preview, this.open = true});

  @override
  State<PreviewCard> createState() => _PreviewCardState();
}

class _PreviewCardState extends State<PreviewCard> {
  late bool _open = widget.open;

  @override
  Widget build(BuildContext context) => Card(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            dense: true,
            leading: const Icon(Icons.phone_android_rounded, color: AdminColors.gold),
            title: const Text('المعاينة الحية'),
            subtitle: const Text('واجهة تطبيق المستخدمين نفسها قبل الحفظ'),
            trailing: Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            onTap: () => setState(() => _open = !_open),
          ),
          if (_open) Padding(padding: const EdgeInsets.only(bottom: 12), child: SizedBox(height: 540, child: widget.preview)),
        ]),
      );
}
