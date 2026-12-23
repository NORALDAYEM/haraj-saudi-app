import 'countries.dart';
import 'custom_content.dart' show CountryInfo;
import 'remote_control.dart';

/// الدول كما ترتبها الإدارة: ما أضافته أولاً بأسمائه وأعلامه، ثم البقية ما لم تُقصر القائمة على المضافة.
class MarketCountries {
  MarketCountries._();

  static CountryInfo? info(String iso) => RemoteControl.current.countries.where((c) => c.iso == iso).firstOrNull;

  static List<CountryInfo> get _known =>
      RemoteControl.current.countries.where((i) => Countries.all.any((c) => c.iso == i.iso)).toList();

  /// ما يظهر أولاً في قائمة الاختيار.
  static List<Country> get first {
    final known = _known;
    if (known.isEmpty) return [for (final iso in Countries.popularIsos) Countries.byIso(iso)];
    return [for (final i in known) if (i.active) Countries.byIso(i.iso)];
  }

  static List<Country> get all {
    final active = first;
    if (_known.isNotEmpty && setting('countries.onlyListed', false) && active.isNotEmpty) return active;
    final off = {for (final i in _known) if (!i.active) i.iso};
    return [for (final c in Countries.all) if (!off.contains(c.iso)) c];
  }

  static String name(Country c) => info(c.iso)?.label ?? c.nameAr;
  static bool matches(Country c, String q) => c.matches(q) || name(c).contains(q.trim());
}
