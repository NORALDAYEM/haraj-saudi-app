import 'package:haraj_admin/flag.dart';

import '../../core/countries.dart';
import '../../core/market_countries.dart';
import '../../core/ui_text.dart';
import '../../main.dart' show NetworkPhoto;

/// علم الدولة: الصورة التي رفعتها الإدارة، أو علمها المرفق مع التطبيق.
class CountryFlag extends StatelessWidget {
  final Country country;
  final double size;
  const CountryFlag(this.country, {super.key, this.size = 20});

  @override
  Widget build(BuildContext context) {
    final url = MarketCountries.info(country.iso)?.imageUrl ?? '';
    if (!url.startsWith('https://')) return FlagImage(country.iso, size: size);
    return ClipRRect(borderRadius: BorderRadius.circular(4), child: NetworkPhoto(url: url, width: size * 1.35, height: size));
  }
}
