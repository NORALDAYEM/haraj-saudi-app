import 'package:haraj_admin/plate_view.dart';

import '../../core/countries.dart';
import '../../core/fine_look.dart';
import '../../core/market_countries.dart';
import '../../core/ui_text.dart';
import 'country_flag.dart';

export 'package:haraj_admin/plate_view.dart' show PlateFormatter, plateComplete, plateText;

/// لوحة المركبة بشكل دولة السائق، بمقاسها وألوانها من الاستوديو.
class VehiclePlate extends StatelessWidget {
  final String plate, iso, kind;
  final double scale;
  final bool sample;
  const VehiclePlate({super.key, required this.plate, required this.iso, required this.kind, this.scale = 1, this.sample = false});

  @override
  Widget build(BuildContext context) {
    final c = Countries.byIso(iso);
    return PlateView(
      plate: plate,
      iso: c.iso,
      // الاسم المختصر كما على اللوحات (الإمارات، UAE)، فلا يصغر حتى لا يُقرأ.
      nameAr: plateCountries[c.iso]?.$1 ?? MarketCountries.name(c),
      nameEn: plateCountries[c.iso]?.$2 ?? c.nameEn.toUpperCase(),
      kind: kind,
      flag: CountryFlag(c, size: 16),
      width: fine('plateWidth') * scale,
      background: fineColor('plateBg'),
      ink: fineColor('plateInk'),
      band: fineColor('plateBand'),
      truckBand: fineColor('plateTruckBand'),
      sample: sample,
    );
  }
}
