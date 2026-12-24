import 'package:flutter/material.dart' as m;
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/control_layouts.dart';
import 'package:haraj_saudi_app/core/custom_content.dart';
import 'package:haraj_saudi_app/core/local_store.dart';
import 'package:haraj_saudi_app/core/ui_text.dart';
import 'package:haraj_saudi_app/features/custom_content.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => RemoteControl.current = const RemoteControl());

  test('الإعداد الغائب يعود للافتراضي والقيمة خارج الحدود تُقص', () {
    final c = RemoteControl.fromJson({
      'values': {'client.chatPollSec': 1, 'client.homePollSec': 9999, 'listings.titleMax': 'نص', 'x.flag': false, 'x.name': 'اسم'},
    });
    expect(c.setting('client.trackPollSec', 5), 5);
    expect(c.setting('client.chatPollSec', 5), 3);
    expect(c.setting('client.homePollSec', 45), 300);
    expect(c.setting('listings.titleMax', 100), 100);
    expect(c.setting('x.flag', true), isFalse);
    expect(c.setting('x.name', ''), 'اسم');
    expect(RemoteControl.fromJson('خطأ').values, isEmpty);
  });

  test('تشابه اسم البائع مع اسم المستخدم لا يجعله مالك الإعلان', () {
    ListingItem item(String sellerId) => ListingItem.fromJson(
        {'id': 'l$sellerId', 'title': 'سيارة', 'categoryId': 'cars', 'priceSar': 10, 'seller': 'محمد', 'sellerId': sellerId})!;
    final st = HarajState()
      ..isLoggedIn = true
      ..phoneVerified = true
      ..userName = 'محمد'
      ..verifiedUserId = 'u1';
    expect(st.isOwnListing(item('u2')), isFalse);
    expect(st.isOwnListing(item('u1')), isTrue);
    st.setPaypalBackendUrl('https://server.test');
    expect(st.isOwnListing(item('')), isFalse);
    st.dispose();
  });

  test('مدد المزاد تتبع أقصى مدة من الإدارة', () {
    expect(auctionDurations().keys, [6, 12, 24, 72, 168, 336]);
    RemoteControl.current = RemoteControl.fromJson({
      'values': {'auction.maxHours': 48},
    });
    expect(auctionDurations().keys, [6, 12, 24, 48]);
  });

  testWidgets('شكل النص من الإدارة: لون وحجم وإخفاء، ومحتوى المستخدم لا يتأثر', (t) async {
    final c = RemoteControl.fromJson({
      'texts': {'حفظ': 'احفظ الآن'},
      'styles': {
        'حفظ': {'color': '#FF0000', 'scale': 1.5, 'bold': true},
        'إلغاء': {'hidden': true},
        'لديك {العدد} رسالة': {'color': '#00FF00', 'scale': 9},
        'خطأ': 'x',
      },
    });
    await t.pumpWidget(m.MaterialApp(
      home: UiTextScope(
        texts: c.texts,
        looks: c.looks,
        child: const Column(children: [Text('حفظ', style: TextStyle(fontSize: 10)), RawText('حفظ'), Text('إلغاء'), Text('لديك 5 رسالة')]),
      ),
    ));
    final save = t.widget<m.Text>(find.text('احفظ الآن')).style!;
    expect((save.color, save.fontSize, save.fontWeight), (const Color(0xFFFF0000), 15.0, FontWeight.w800));
    expect(t.widget<m.Text>(find.text('حفظ')).style, isNull);
    expect(find.text('إلغاء'), findsNothing);
    expect(t.widget<m.Text>(find.text('لديك 5 رسالة')).style!.color, const Color(0xFF00FF00));
    expect(c.looks['لديك {العدد} رسالة']!.scale, 1.6);
    expect(c.looks.containsKey('خطأ'), isFalse);
  });

  testWidgets('رمز اختارت له الإدارة صورة يظهر بها، والباقي رمز', (t) async {
    addTearDown(() => Icon.custom = const {});
    Icon.custom = {'g_${Icons.close_rounded.codePoint.toRadixString(16)}': 'https://server.test/api/media/${'a' * 32}'};
    await t.pumpWidget(const m.MaterialApp(home: Row(children: [Icon(Icons.close_rounded, size: 20), Icon(Icons.search_rounded)])));
    expect(find.byType(NetworkPhoto), findsOneWidget);
    expect(t.widget<NetworkPhoto>(find.byType(NetworkPhoto)).width, 20);
    t.takeException();
  });

  group('الترتيب', () {
    test('بلا تعديل يطابق الشكل الحالي', () {
      expect(resolveLayout('nav.tabs', null), ['home', 'auctions', 'add', 'deliver', 'chats', 'profile']);
      expect(resolveLayout('home.sections', null), ['categories', 'search', 'announcement', 'banner', 'tiles']);
      expect(resolveLayout('listing.ownerActions', null), ['bump', 'feature', 'cover', 'sold', 'delete']);
    });

    test('المجهول يُتجاهل والناقص يوضع في موضعه والمقفل لا يُخفى', () {
      final out = resolveLayout('nav.tabs', const [
        ControlSlot('chats', true),
        ControlSlot('ghost', true),
        ControlSlot('home', false),
        ControlSlot('auctions', false),
        ControlSlot('chats', true),
        ControlSlot('profile', false),
      ]);
      expect(out, ['chats', 'home', 'add', 'deliver', 'profile']);
    });

    test('المعرّفات لا تتكرر داخل القائمة الواحدة', () {
      final keys = [for (final i in controlItems) '${i.layout}/${i.id}'];
      expect(keys.toSet().length, keys.length);
    });
  });

  test('الخيار المعطّل لا يُعرض للاختيار ويبقى اسمه للبيانات القديمة', () {
    final c = RemoteControl.fromJson({
      'options': {
        'listing.conditions': [
          {'id': 'مستعمل', 'label': 'سبق استعماله', 'active': false},
          {'id': 'مجدد', 'label': 'مجدد من المصنع', 'active': true},
        ],
      },
    });
    final ids = c.activeOptions('listing.conditions').map((o) => o.id);
    expect(ids, containsAll(['مجدد', 'جديد']));
    expect(ids, isNot(contains('مستعمل')));
    expect(c.optionLabel('listing.conditions', 'مستعمل'), 'سبق استعماله');
    expect(c.activeOptions('listing.conditions', keep: 'مستعمل').last.id, 'مستعمل');
    expect(c.optionLabel('listing.conditions', 'قديم جداً'), 'قديم جداً');
  });

  test('الجملة ذات القيمة المتغيرة تأخذ الصياغة الجديدة وتحتفظ بقيمها', () {
    final c = RemoteControl.fromJson({
      'texts': {'طلب صداقة': 'دعوة صداقة'},
      'templates': {
        '{الاسم} أرسل لك طلب صداقة': 'وصلك طلب صداقة من {الاسم}',
        '{س} أرسل': 'عام {س}',
        'السعر {السعر} (تقريباً)': 'بسعر {السعر}',
      },
    });
    expect(applyTexts(c.texts, 'طلب صداقة'), 'دعوة صداقة');
    expect(applyTexts(c.texts, 'سارة (أم علي) أرسل لك طلب صداقة'), 'وصلك طلب صداقة من سارة (أم علي)');
    expect(applyTexts(c.texts, 'السعر 50\nريال (تقريباً)'), 'بسعر 50\nريال');
    expect(applyTexts(c.texts, 'سعر 50 تقريباً'), 'سعر 50 تقريباً');
  });

  test('خانات ومربعات الإدارة: المجهول يُتجاهل ولا يعطل الباقي', () {
    final c = RemoteControl.fromJson({
      'values': {'payments.sarPerUsd': 3.8},
      'listingFields': [
        {'id': 'f1', 'label': 'الموديل', 'type': 'number', 'required': true, 'categories': ['cars']},
        {'id': 'f2', 'label': 'لاحق', 'type': 'color'},
        {'id': 'f3', 'label': 'فارغ', 'type': 'choice', 'options': []},
        'خطأ',
      ],
      'tiles': [
        {'id': 't1', 'label': 'سيارات', 'place': 'home', 'target': 'category', 'value': 'cars', 'imageUrl': 'http://غير-آمن'},
        {'id': 't2', 'label': 'لاحق', 'place': 'home', 'target': 'game', 'value': 'x'},
      ],
    });
    expect(c.listingFields.map((f) => f.id), ['f1']);
    expect(c.listingFields.single.showsIn('cars'), isTrue);
    expect(c.listingFields.single.showsIn('phones'), isFalse);
    expect(c.tiles.single.imageUrl, isEmpty);
    RemoteControl.current = c;
    expect(HarajState.usdToSar, 3.8);
  });

  testWidgets('نموذج الخانات: يمنع الناقص ويرسل القيم المعبأة، ويحتفظ بخيار حذفته الإدارة', (t) async {
    final fields = ListingField.listFrom([
      {'id': 'f1', 'label': 'الموديل', 'type': 'number', 'required': true},
      {'id': 'f2', 'label': 'اللون', 'type': 'choice', 'options': ['أبيض', 'أسود']},
      {'id': 'f3', 'label': 'فل كامل', 'type': 'bool'},
    ]);
    final initial = ListingAttribute.listFrom([
      {'id': 'f2', 'label': 'اللون', 'type': 'choice', 'value': 'ذهبي'},
    ]);
    final key = GlobalKey<ListingFieldsFormState>();
    await t.pumpWidget(m.MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ListingFieldsForm(key: key, fields: fields, initial: initial)))));
    expect(find.text('ذهبي'), findsOneWidget);
    expect(key.currentState!.validate(), contains('الموديل'));
    await t.enterText(find.byType(TextField), '٢٠٢٤');
    await t.tap(find.byType(Switch));
    await t.pump();
    expect(key.currentState!.validate(), isNull);
    expect(key.currentState!.values, {'f1': '2024', 'f2': 'ذهبي', 'f3': true});
    await t.enterText(find.byType(TextField), 'قديم');
    expect(key.currentState!.validate(), contains('رقماً'));
  });

  testWidgets('وصول نص جديد يغيّر const Text والحقول والتلميحات، ولا يمس RawText', (t) async {
    final key = GlobalKey<_HostState>();
    await t.pumpWidget(_Host(key: key));
    expect(find.text('حفظ'), findsNWidgets(2));
    expect(find.text('الاسم'), findsOneWidget);
    expect(find.byTooltip('إغلاق'), findsOneWidget);

    key.currentState!.push({'حفظ': 'تأكيد الحفظ', 'الاسم': 'اسمك الكامل', 'إغلاق': 'خروج'});
    await t.pumpAndSettle();
    expect(find.text('تأكيد الحفظ'), findsOneWidget);
    expect(find.text('حفظ'), findsOneWidget, reason: 'RawText يبقى كما كتبه المستخدم');
    expect(find.text('اسمك الكامل'), findsOneWidget);
    expect(find.byTooltip('خروج'), findsOneWidget);

    key.currentState!.push(const {});
    await t.pumpAndSettle();
    expect(find.text('حفظ'), findsNWidgets(2));
    expect(find.text('الاسم'), findsOneWidget);
  });

  test('التحكم والخلفيات تُحفظ وتُستعاد دون اتصال', () async {
    SharedPreferences.setMockInitialValues({
      'remote_config':
          '{"control":{"v":1,"rev":7,"values":{"client.chatPollSec":9},"texts":{"حفظ":"تأكيد"},'
              '"layouts":{"nav.tabs":[{"id":"home","visible":true},{"id":"auctions","visible":false}]}},'
              '"ambience":{"music":{"on":true}},"appPermissions":{"items":[]}}',
    });
    final store = LocalStore();
    await store.init();
    final st = HarajState();
    await st.attachStore(store);
    expect(st.control.rev, 7);
    expect(setting('client.chatPollSec', 5), 9);
    expect(st.control.visibleIds('nav.tabs'), ['home', 'add', 'deliver', 'chats', 'profile']);
    expect(st.ambienceCfg['music'], isNotNull);
    await st.saveNow();
    final again = HarajState();
    await again.attachStore(store);
    expect(again.control.texts['حفظ'], 'تأكيد');
    st.dispose();
    again.dispose();
  });
}

class _Host extends StatefulWidget {
  const _Host({super.key});
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  Map<String, String> texts = const {};
  void push(Map<String, String> v) => setState(() {
        texts = v;
        RemoteControl.current = RemoteControl(texts: v);
      });

  @override
  Widget build(BuildContext context) => UiTextScope(
        texts: texts,
        child: const m.MaterialApp(
          home: Scaffold(
            body: Column(children: [
              Text('حفظ'),
              RawText('حفظ'),
              TextField(decoration: InputDecoration(labelText: 'الاسم')),
              IconButton(tooltip: 'إغلاق', onPressed: null, icon: Icon(Icons.close)),
            ]),
          ),
        ),
      );
}
