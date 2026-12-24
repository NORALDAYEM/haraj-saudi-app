import 'dart:async';

import 'package:url_launcher/url_launcher.dart';

import '../../core/fine_look.dart';
import '../../core/remote_control.dart';
import '../../core/ui_text.dart';
import '../../main.dart';
import '../cart.dart';
import '../shared/uia_widgets.dart';

/// أجزاء طلب السلة المشتركة بين «طلباتي» وشاشة الطلبات والتنبيه الوارد.

String orderStatusLabel(CartOrder o) => switch (o.status) {
      'pending' => 'بانتظار القبول',
      'accepted' => 'قيد التحضير',
      'ready' => o.courierStatus == 'onTheWay' ? 'في الطريق إليك' : o.mode != 'pickup' ? 'جاهز للتوصيل' : 'جاهز للاستلام',
      'delivered' => 'مكتمل',
      'rejected' => 'اعتذر البائع',
      _ => 'ملغي',
    };

String courierLabel(CartOrder o) => switch (o.courierStatus) {
      'waiting' => 'يُطلب المندوب عند جاهزية الطلب',
      'pending' => 'نبحث عن أقرب مندوب',
      'assigned' => 'المندوب في طريقه إلى المتجر',
      'onTheWay' => 'المندوب في طريقه إلى العميل',
      'delivered' => 'سلّم المندوب الطلب',
      _ => 'أُلغي طلب المندوب',
    };

Future<void> openExternal(BuildContext context, Uri uri) async {
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) showAppSnack(context, 'تعذر الفتح', error: true);
}

/// قرار المتجر في طلب: القبول بمدة تحضيره، أو الاعتذار بسببه.
class OrderReply {
  final String status, reason;
  final int? prep;
  const OrderReply(this.status, {this.reason = '', this.prep});
}

/// يسأل عن مدة التحضير حسب إعداد الإدارة. null يعني أنه تراجع.
Future<OrderReply?> askAccept(BuildContext context) async {
  final mode = setting('store.prepTime', 'optional');
  if (mode == 'off') return const OrderReply('accepted');
  return showUiaSheet<OrderReply>(context, builder: (_) => _PrepSheet(required: mode == 'required'));
}

class _PrepSheet extends StatefulWidget {
  final bool required;
  const _PrepSheet({required this.required});

  @override
  State<_PrepSheet> createState() => _PrepSheetState();
}

class _PrepSheetState extends State<_PrepSheet> {
  int _min = 20;

  @override
  Widget build(BuildContext context) => SheetBody(
        title: 'مدة تحضير الطلب',
        subtitle: 'يراها العميل، فيعرف متى يجهز طلبه.',
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton.filledTonal(tooltip: 'أقل', onPressed: _min <= 5 ? null : () => setState(() => _min -= 5), icon: const Icon(Icons.remove_rounded)),
            SizedBox(width: 130, child: Text('$_min دقيقة', textAlign: TextAlign.center, style: context.txTitle)),
            IconButton.filledTonal(tooltip: 'أكثر', onPressed: _min >= 600 ? null : () => setState(() => _min += 5), icon: const Icon(Icons.add_rounded)),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            for (final m in const [10, 15, 20, 30, 45, 60, 90]) PickChip(label: '$m', selected: _min == m, onSelected: (_) => setState(() => _min = m)),
          ]),
          const SizedBox(height: 16),
          BusyButton(onPressed: () => Navigator.pop(context, OrderReply('accepted', prep: _min)), icon: Icons.check_rounded, label: 'قبول الطلب'),
          if (!widget.required) TextButton(onPressed: () => Navigator.pop(context, const OrderReply('accepted')), child: const Text('قبول بلا مدة')),
        ],
      );
}

/// سبب الاعتذار: جاهز أو مكتوب، وإجباري إن طلبته الإدارة.
Future<OrderReply?> askDecline(BuildContext context) => showUiaSheet<OrderReply>(context, builder: (_) => const _DeclineSheet());

class _DeclineSheet extends StatefulWidget {
  const _DeclineSheet();

  @override
  State<_DeclineSheet> createState() => _DeclineSheetState();
}

class _DeclineSheetState extends State<_DeclineSheet> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final reason = _text.text.trim();
    if (reason.isEmpty && setting('store.rejectReason', false)) {
      setState(() => _error = 'اكتب سبب الاعتذار للعميل');
      return;
    }
    Navigator.pop(context, OrderReply('rejected', reason: reason));
  }

  @override
  Widget build(BuildContext context) => SheetBody(
        title: 'الاعتذار عن الطلب',
        subtitle: 'يصل السبب إلى العميل، ولا يمكن التراجع بعد الإرسال.',
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final r in const ['نفدت كمية صنف في الطلب', 'المتجر مزدحم الآن', 'سنغلق بعد قليل', 'الموقع خارج نطاق التوصيل'])
              PickChip(label: r, selected: _text.text == uiText(r), onSelected: (_) => setState(() => _text.text = uiText(r)!)),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            maxLength: 150,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(labelText: uiText('سبب آخر'), counterText: '', errorText: uiText(_error)),
          ),
          const SizedBox(height: 16),
          BusyButton(onPressed: _send, color: context.palette.danger, icon: Icons.block_rounded, label: 'اعتذار عن الطلب'),
        ],
      );
}

/// أصناف الطلب بكمياتها وإضافاتها. [scale] لتكبيرها على شاشة المطبخ.
class OrderItems extends StatelessWidget {
  final CartOrder order;
  final double scale;
  final bool prices;
  const OrderItems(this.order, {super.key, this.scale = 1, this.prices = true});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    TextStyle size(TextStyle s) => s.copyWith(fontSize: (s.fontSize ?? 14) * scale);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final l in order.items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              constraints: BoxConstraints(minWidth: 30 * scale),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
              child: RawText('${l.qty}×', textAlign: TextAlign.center, style: size(context.txStrong).copyWith(color: p.primary)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RawText(l.title, style: size(context.txStrong)),
                if (l.options.isNotEmpty) RawText(l.optionsLabel, style: size(context.txSub)),
              ]),
            ),
            if (prices) ...[const SizedBox(width: 8), RawText(formatSar(l.price * l.qty), style: size(context.txSub))],
          ]),
        ),
    ]);
  }
}

/// المندوب ورمزه: البائع يعطيه رمز الاستلام، والعميل رمز التسليم.
class CourierBox extends StatelessWidget {
  final CartOrder order;
  final bool selling;
  const CourierBox(this.order, {super.key, required this.selling});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = order.delivery;
    final code = '${d['code'] ?? ''}', name = '${d['driverName'] ?? ''}', phone = '${d['driverPhone'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        IconLine(Icons.delivery_dining_rounded, courierLabel(order), style: context.txStrong),
        if (name.isNotEmpty)
          IconLine(
            Icons.badge_rounded,
            name,
            raw: true,
            trailing: phone.isEmpty ? null : IconButton.filledTonal(tooltip: 'اتصال بالمندوب', onPressed: () => contactPhone(context, phone), icon: const Icon(Icons.call_rounded, size: 20)),
          ),
        if (code.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(selling ? 'أعطِ المندوب رمز الاستلام' : 'أعطِ المندوب رمز التسليم عند وصول الطلب', textAlign: TextAlign.center, style: context.txSub),
          RawText(code, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: context.txTitle.copyWith(fontSize: 28, letterSpacing: 8, color: p.primary)),
        ],
      ]),
    );
  }
}

/// لون حالة الطلب على شاشة الطلبات، من الاستوديو.
Color orderColor(BuildContext context, String status) => switch (status) {
      'pending' => fineColor('boardNew') ?? context.palette.danger,
      'accepted' => fineColor('boardPrep') ?? context.palette.gold,
      'ready' => fineColor('boardReady') ?? context.palette.success,
      _ => context.palette.muted,
    };
