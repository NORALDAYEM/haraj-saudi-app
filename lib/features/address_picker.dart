import '../core/market_countries.dart';
import '../core/ui_text.dart';
import 'package:geocoding/geocoding.dart' as geocoding;

import '../main.dart';
import 'shared/country_flag.dart';
import 'shared/uia_widgets.dart';

/// عنوان مختار من القوائم: الدولة، المنطقة، المدينة، الحي.
class PickedAddress {
  final Country country;
  final String region;
  final String city;
  final String district;
  const PickedAddress({required this.country, this.region = '', this.city = '', this.district = ''});

  /// العنوان كاملاً من الأصغر للأكبر.
  String get label => [district, city, region, country.nameAr].where((x) => x.trim().isNotEmpty).join('، ');

  /// يحوّل العنوان إلى نقطة على الخريطة (تقريبية حتى يضبطها المستخدم بالدبوس).
  Future<GeoPoint?> locate() async {
    final queries = [
      [district, city, region, country.nameAr],
      [city, region, country.nameAr],
      [region, country.nameAr],
      [country.nameAr],
    ].map((parts) => parts.where((x) => x.trim().isNotEmpty).join(', ')).where((q) => q.isNotEmpty).toSet();
    for (final q in queries) {
      try {
        final hits = await geocoding.locationFromAddress(q).timeout(const Duration(seconds: 8));
        if (hits.isNotEmpty) {
          return GeoPoint(
            latitude: hits.first.latitude,
            longitude: hits.first.longitude,
            district: district.isEmpty ? null : district,
            city: city.isEmpty ? null : city,
            region: region.isEmpty ? null : region,
            country: country.nameAr,
          );
        }
      } catch (_) {}
    }
    return null;
  }
}

/// نافذة اختيار العنوان بقوائم منسدلة متدرجة حسب الدولة.
Future<PickedAddress?> showAddressPicker(BuildContext context, HarajState st,
    {String title = 'اختيار العنوان', String region = '', String city = '', String district = ''}) {
  return showUiaSheet<PickedAddress>(
    context,
    builder: (_) => _AddressSheet(st: st, title: title, region: region, city: city, district: district),
  );
}

/// حقل عنوان: يفتح القوائم المنسدلة المترابطة (الدولة ← المنطقة ← المدينة ← الحي) بدل الكتابة.
class AddressField extends StatelessWidget {
  final HarajState st;
  final String label;
  final String region, city, district;
  final ValueChanged<PickedAddress> onPicked;
  final IconData icon;
  const AddressField({
    super.key,
    required this.st,
    required this.label,
    required this.onPicked,
    this.region = '',
    this.city = '',
    this.district = '',
    this.icon = Icons.place_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = [district, city, region].where((x) => x.trim().isNotEmpty).join('، ');
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final a = await showAddressPicker(context, st, title: label, region: region, city: city, district: district);
        if (a != null) onPicked(a);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), suffixIcon: const Icon(Icons.arrow_drop_down_rounded)),
        child: Text(text.isEmpty ? 'اختر من القائمة' : text,
            maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong.copyWith(color: text.isEmpty ? p.muted : null)),
      ),
    );
  }
}

class _AddressSheet extends StatefulWidget {
  final HarajState st;
  final String title;
  final String region, city, district;
  const _AddressSheet({required this.st, required this.title, this.region = '', this.city = '', this.district = ''});

  @override
  State<_AddressSheet> createState() => _AddressSheetState();
}

class _AddressSheetState extends State<_AddressSheet> {
  late Country _country = widget.st.country;
  Map<String, Map<String, List<String>>> _geo = const {};
  bool _loading = false;
  String? _error;
  String _region = '';
  String _city = '';
  String _district = '';

  @override
  void initState() {
    super.initState();
    _region = widget.region.isNotEmpty ? widget.region : widget.st.region;
    if (widget.region.isNotEmpty) {
      _city = widget.city;
      _district = widget.district;
    }
    _loadGeo();
  }

  Future<void> _loadGeo() async {
    final cc = _country.iso;
    if (cc == widget.st.shownCountry && widget.st.geo.isNotEmpty) {
      setState(() => _geo = widget.st.geo);
      _fixSelection();
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.st.api.get('/api/geo?country=$cc');
      final raw = data['regions'];
      final next = <String, Map<String, List<String>>>{
        if (raw is Map)
          for (final r in raw.entries)
            if (r.value is Map)
              r.key.toString(): {
                for (final c in (r.value as Map).entries)
                  c.key.toString(): c.value is List ? [for (final d in c.value as List) d.toString()] : <String>[],
              },
      };
      if (!mounted || cc != _country.iso) return;
      setState(() => _geo = next);
    } catch (e) {
      if (!mounted || cc != _country.iso) return;
      setState(() {
        _geo = const {};
        _error = friendlyError(e);
      });
    } finally {
      if (mounted && cc == _country.iso) setState(() => _loading = false);
    }
    // بعد خطأ الاتصال يبقى ما اختاره المستخدم حتى تنجح إعادة المحاولة.
    if (_error == null) _fixSelection();
  }

  void _fixSelection() {
    if (!_geo.containsKey(_region)) {
      _region = '';
      _city = '';
      _district = '';
    } else if (!(_geo[_region]?.containsKey(_city) ?? false)) {
      _city = '';
      _district = '';
    } else if (!(_geo[_region]?[_city]?.contains(_district) ?? false)) {
      _district = '';
    }
    if (mounted) setState(() {});
  }

  Future<void> _pickCountry() async {
    final c = await showUiaSheet<Country>(
      context,
      builder: (ctx) => _CountryList(selected: _country),
    );
    if (c == null || c.iso == _country.iso) return;
    setState(() {
      _country = c;
      _region = '';
      _city = '';
      _district = '';
      _geo = const {};
    });
    _loadGeo();
  }

  Widget _dropdown(String label, IconData icon, String value, List<String> items, ValueChanged<String> onChanged) {
    return DropdownButtonFormField<String>(
      key: ValueKey('$label-${items.length}-$value'),
      initialValue: items.contains(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
      items: [for (final x in items) DropdownMenuItem(value: x, child: Text(x, overflow: TextOverflow.ellipsis))],
      onChanged: items.isEmpty ? null : (v) => onChanged(v ?? ''),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final regions = _geo.keys.toList();
    final cities = _region.isEmpty ? <String>[] : (_geo[_region]?.keys.toList() ?? <String>[]);
    final districts = _region.isEmpty || _city.isEmpty ? <String>[] : (_geo[_region]?[_city] ?? <String>[]);
    final picked = PickedAddress(country: _country, region: _region, city: _city, district: _district);
    return SheetBody(
      title: widget.title,
      children: [
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _pickCountry,
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'الدولة', prefixIcon: Icon(Icons.public_rounded)),
                child: Row(
                  children: [
                    CountryFlag(_country, size: 22),
                    const SizedBox(width: 8),
                    Expanded(child: RawText(MarketCountries.name(_country), style: context.txStrong)),
                    const Icon(Icons.arrow_drop_down_rounded),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              InfoNote(Icons.cloud_off_rounded, _error!, color: p.danger, trailing: TextButton(onPressed: _loadGeo, child: const Text('إعادة المحاولة')))
            else if (regions.isEmpty)
              const InfoNote(Icons.map_rounded, 'لا توجد مناطق مسجلة لهذه الدولة بعد، حدد المكان على الخريطة.')
            else ...[
              _dropdown('المنطقة', Icons.map_rounded, _region, regions, (v) {
                setState(() {
                  _region = v;
                  _city = '';
                  _district = '';
                });
              }),
              const SizedBox(height: 12),
              _dropdown('المدينة', Icons.location_city_rounded, _city, cities, (v) {
                setState(() {
                  _city = v;
                  _district = '';
                });
              }),
              const SizedBox(height: 12),
              _dropdown('الحي', Icons.holiday_village_rounded, _district, districts, (v) => setState(() => _district = v)),
            ],
            const SizedBox(height: 12),
            InfoNote(Icons.place_rounded, picked.label),
            const SizedBox(height: 16),
            BusyButton(onPressed: () => Navigator.pop(context, picked), icon: Icons.check_rounded, label: 'اعتماد العنوان'),
      ],
    );
  }
}

class _CountryList extends StatefulWidget {
  final Country selected;
  const _CountryList({required this.selected});

  @override
  State<_CountryList> createState() => _CountryListState();
}

class _CountryListState extends State<_CountryList> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final popular = MarketCountries.first;
    final rest = MarketCountries.all.where((c) => !popular.contains(c));
    final list = [...popular, ...rest].where((c) => MarketCountries.matches(c, _q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: false,
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(hintText: 'ابحث عن دولة', prefixIcon: Icon(Icons.search_rounded)),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const StateView.empty(Icons.search_off_rounded, 'لا توجد دولة بهذا الاسم')
                : ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) {
                final c = list[i];
                return ListTile(
                  leading: CountryFlag(c, size: 24),
                  title: RawText(MarketCountries.name(c)),
                  trailing: c.iso == widget.selected.iso ? const Icon(Icons.check_rounded) : null,
                  onTap: () => Navigator.pop(context, c),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
