import '../core/fine_look.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'bar_skins.dart';

/// خانة البحث في الإعلانات (الرئيسية والخريطة): تبقى مطابقة لنص البحث الحالي، وفيها زر مسح.
class ListingSearchField extends StatefulWidget {
  final HarajState st;

  /// بداية مفاتيح شكله في الاستوديو: `homeField` للرئيسية و`mapField` للخريطة.
  final String look;
  const ListingSearchField(this.st, {super.key, this.look = 'homeField'});

  @override
  State<ListingSearchField> createState() => _ListingSearchFieldState();
}

class _ListingSearchFieldState extends State<ListingSearchField> {
  late final _text = TextEditingController(text: widget.st.query);

  /// المسح من مكان آخر («مسح التصفية» أو شاشة ثانية) يصل إلى الخانة.
  void _sync() {
    if (_text.text != widget.st.query) _text.text = widget.st.query;
  }

  @override
  void initState() {
    super.initState();
    widget.st.addListener(_sync);
  }

  @override
  void didUpdateWidget(ListingSearchField old) {
    super.didUpdateWidget(old);
    if (old.st == widget.st) return;
    old.st.removeListener(_sync);
    widget.st.addListener(_sync);
  }

  @override
  void dispose() {
    widget.st.removeListener(_sync);
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.look;
    Color? tint(String k) => context.tint('$look$k') ?? context.tint('homeField$k');
    final ink = tint('Ink');
    final line = fineText('homeBoxStyle') == 'slim' ? BorderSide(color: fieldLine(context), width: 1.2) : BorderSide.none;
    final style = Theme.of(context).textTheme.bodyLarge ?? const TextStyle(fontSize: 16);
    return ValueListenableBuilder(
      valueListenable: _text,
      builder: (context, v, _) => TextField(
      controller: _text,
      onChanged: widget.st.setQuery,
      onSubmitted: (_) => widget.st.searchNow(),
      textInputAction: TextInputAction.search,
      style: style.fine('${look}Text', ink).fineFont(look),
      decoration: InputDecoration(
        hintText: widget.st.tx('home.searchHint', 'ابحث عن سيارة، شقة، جوال...'),
        hintStyle: style.fine('${look}Text', ink?.withValues(alpha: 0.6) ?? context.palette.muted).fineFont(look),
        isDense: true,
        prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 34),
        suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 34),
        prefixIcon: Icon(Icons.search_rounded, size: fine('${look}Icon'), color: tint('IconColor') ?? headTone(context)),
        suffixIcon: v.text.isEmpty
            ? null
            : IconButton(tooltip: 'مسح البحث', icon: Icon(Icons.close_rounded, color: ink ?? context.palette.muted), onPressed: () => widget.st.setQuery('')),
        contentPadding: EdgeInsets.symmetric(vertical: fine('${look}Height')),
        filled: true,
        fillColor: tint('Color') ?? context.palette.card,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(fine('${look}Radius')), borderSide: line),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(fine('${look}Radius')), borderSide: line),
      ),
      ),
    );
  }
}

/// آخر قائمة الإعلانات: ظهوره يحمّل الدفعة التالية، وعند الخطأ زر لإعادة المحاولة.
class LoadMoreFooter extends StatelessWidget {
  final HarajState st;
  const LoadMoreFooter({super.key, required this.st});

  @override
  Widget build(BuildContext context) {
    final failed = st.searchError != null;
    if (!st.hasMore && !failed) return const SizedBox(height: 8);
    if (!failed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) st.loadMore();
      });
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: failed
            ? TextButton.icon(
                onPressed: st.hasMore ? st.loadMore : st.searchNow,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('تعذر التحميل، أعد المحاولة'),
              )
            : const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4)),
      ),
    );
  }
}
