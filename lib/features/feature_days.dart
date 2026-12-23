import '../core/ui_text.dart';
import '../main.dart';
import 'promote.dart';
import 'shared/uia_widgets.dart';

/// المستخدم يكتب أيام التمييز بنفسه؟ (تحددها الإدارة)
bool get featureByDays => setting('feature.freeDays', false);

/// سعر التمييز بالأيام: معادلة الخادم نفسها (backend/feature_price.js)، وهو من يحسب ويخصم.
int featureCost(int days, {required int base, required int span, bool job = false}) {
  final day = setting(job ? 'feature.jobDayCostCoins' : 'feature.dayCostCoins', 0);
  return day > 0 ? day * days : (base * days / (span < 1 ? 1 : span)).ceil();
}

/// ما يُرسل للخادم: الأيام والسعر الذي وافق عليه المستخدم. فارغ للمدة الثابتة.
Map<String, dynamic> featureBody(int? days, int cost) => days == null ? const {} : {'featuredDays': days, 'maxCost': cost};

/// نص الخطأ إن خرجت الأيام عن حدود الإدارة.
String? featureDaysError(int? days) {
  final min = setting('feature.minDays', 1);
  final max = setting('feature.maxDays', 90);
  return days == null || days < min || days > max ? 'اكتب عدد الأيام من $min إلى $max' : null;
}

/// تأكيد التمييز: بالأيام التي يكتبها، أو بالمدة الثابتة. يعيد جسم الطلب، أو null إن تراجع.
Future<Map<String, dynamic>?> confirmFeature(BuildContext context, HarajState st,
    {required bool extend, required int base, required int span, bool job = false, required String benefit}) async {
  final title = extend ? 'تمديد التمييز' : 'تمييز الإعلان';
  if (!featureByDays) {
    final ok = await confirmCoinPurchase(context, st,
        title: title, description: '$benefit ${uiText('المدة $span أيام.')}', cost: base, confirmLabel: 'ميّز إعلاني');
    return ok ? const {} : null;
  }
  final days = await showUiaSheet<int>(
    context,
    builder: (_) => FeatureDaysSheet(st: st, title: title, benefit: benefit, initial: span, cost: (d) => featureCost(d, base: base, span: span, job: job)),
  );
  return days == null ? null : featureBody(days, featureCost(days, base: base, span: span, job: job));
}

/// خانة أيام التمييز مع اختصارات جاهزة.
class FeatureDaysField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<int?> onChanged;
  const FeatureDaysField({super.key, required this.controller, required this.onChanged});

  static int? parse(String s) => int.tryParse(normalizeDigits(s).trim());

  @override
  Widget build(BuildContext context) {
    final now = parse(controller.text);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        onChanged: (v) => onChanged(parse(v)),
        decoration: InputDecoration(
          labelText: 'عدد أيام التمييز',
          prefixIcon: const Icon(Icons.calendar_month_rounded),
          helperText: featureDaysError(now),
          helperStyle: TextStyle(color: context.palette.danger),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final d in const [1, 3, 7, 15, 30, 60])
          if (featureDaysError(d) == null)
            PickChip(
              label: '$d يوم',
              selected: now == d,
              onSelected: (_) {
                controller.text = '$d';
                onChanged(d);
              },
            ),
      ]),
    ]);
  }
}

class FeatureDaysSheet extends StatefulWidget {
  final HarajState st;
  final String title;
  final String benefit;
  final int initial;

  /// null: بلا سعر (تمييز المشرف).
  final int Function(int days)? cost;
  const FeatureDaysSheet({super.key, required this.st, required this.title, required this.benefit, required this.initial, this.cost});

  @override
  State<FeatureDaysSheet> createState() => _FeatureDaysSheetState();
}

class _FeatureDaysSheetState extends State<FeatureDaysSheet> {
  late int? _days = widget.initial.clamp(setting('feature.minDays', 1), setting('feature.maxDays', 90));
  late final _ctrl = TextEditingController(text: '$_days');

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final days = _days;
    final valid = featureDaysError(days) == null;
    final cost = valid ? widget.cost?.call(days!) : null;
    final short = widget.st.liveMode && cost != null && cost > widget.st.goldCoins;
    return SheetBody(title: widget.title, subtitle: widget.benefit, children: [
      FeatureDaysField(controller: _ctrl, onChanged: (d) => setState(() => _days = d)),
      const SizedBox(height: 16),
      if (cost != null) ...[
        InfoNote(Icons.monetization_on_rounded, 'التكلفة: $cost عملة • رصيدك ${widget.st.goldCoins}', color: short ? p.danger : p.gold),
        const SizedBox(height: 12),
      ],
      if (short)
        BusyButton(
          color: p.gold,
          icon: Icons.add_card_rounded,
          label: 'شحن العملات',
          onPressed: () {
            Navigator.pop(context);
            openCoinStore(context, widget.st);
          },
        )
      else
        BusyButton(
          color: p.gold,
          icon: Icons.workspace_premium_rounded,
          label: 'ميّز الإعلان',
          onPressed: valid ? () => Navigator.pop(context, days) : null,
        ),
    ]);
  }
}
