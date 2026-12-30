import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';

// Match the catalogue's source labels before display translations. Broad category
// membership and brand alone are never enough to recommend an item.
final _sizes = RegExp(
  r'\b(?:\d+\s*x\s*)?\d+(?:\.\d+)?\s*(?:ml|l|litres?|kg|gm?|grams?|mg|pcs?|packs?)\b|\bpack of \d+\b',
);
final _punctuation = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
String _clean(String value) => value
    .toLowerCase()
    .replaceAll(_sizes, ' ')
    .replaceAll(_punctuation, ' ')
    .trim();

const _families = <String, List<String>>{
  'face wash': ['face wash', 'facewash', 'facial cleanser', 'face cleanser'],
  'scrub': ['face scrub', 'facial scrub'],
  'moisturiser': ['moisturizer', 'moisturiser', 'face cream'],
  'sunscreen': ['sunscreen', 'sunblock'],
  'serum': ['face serum', 'facial serum'],
  'lotion': ['body lotion', 'body cream'],
  'foot cream': ['foot care cream', 'foot cream'],
  'shampoo': ['shampoo'],
  'conditioner': ['conditioner'],
  'hair oil': ['hair oil', 'kesh tel'],
  'handwash': ['handwash', 'hand wash', 'liquid hand soap'],
  'soap': ['soap', 'bathing bar', 'beauty bar'],
  'toothpaste': [
    'toothpaste',
    'tooth paste',
    'dental cream',
    'toothpowder',
    'tooth powder',
  ],
  'toothbrush': ['toothbrush', 'tooth brush'],
  'mouthwash': ['mouthwash', 'mouth wash'],
  'laundry': [
    'detergent',
    'stain remover',
    'matic front load',
    'matic top load',
    'oxi action',
  ],
  'dishwash': ['dishwash', 'dish wash', 'dishwashing'],
  'floor cleaner': ['floor cleaner'],
  'toilet cleaner': ['toilet cleaner', 'flushmatic'],
  'noodles': ['noodle', 'noodles', 'ramen', 'ramyun'],
  'pasta': ['pasta', 'pazzta'],
  'chips': ['chips', 'wafers', 'crunchex', 'crunchem'],
  'savouries': ['bhujia', 'makhana', 'namkeen', 'tedhe medhe'],
  'biscuits': [
    'biscuits',
    'biscuit',
    'cookies',
    'cookie',
    'good day',
    'little hearts',
    'oreo',
  ],
  'tea': ['tea', 'chai'],
  'coffee': ['coffee', 'nescafe'],
  'milk': ['milk'],
  'cereal': ['corn flakes', 'cornflakes', 'muesli', 'oats'],
  'honey': ['honey'],
  'juice': ['fruit drink', 'juice'],
  'water': ['mineral water', 'drinking water', 'copper water'],
  'ghee': ['ghee'],
  'rice': ['basmati rice'],
  'masala': ['masala', 'spice mix'],
  'glue': ['glue', 'adhesive'],
};
const _companions = [
  {'face wash', 'scrub', 'moisturiser', 'sunscreen', 'serum', 'lotion'},
  {'shampoo', 'conditioner', 'hair oil'},
  {'toothpaste', 'toothbrush', 'mouthwash'},
  {'soap', 'handwash'},
  {'chips', 'savouries'},
  {'tea', 'coffee', 'biscuits'},
  {'milk', 'cereal', 'honey'},
  {'rice', 'masala', 'ghee'},
  {'noodles', 'pasta'},
];

String? _family(String name) {
  final words = ' $name ';
  for (final entry in _families.entries) {
    if (entry.value.any((phrase) => words.contains(' $phrase '))) {
      return entry.key;
    }
  }
  return null;
}

List<Product> relatedProducts(
  Product selected,
  Iterable<Product> candidates,
  String store, {
  Map<String, int> preferences = const {},
  Set<String> hidden = const {},
}) {
  final name = _clean(selected.name);
  final family = _family(name);
  final brand = _clean(selected.brand);
  final seen = {selected.id, ...hidden};
  final matches =
      <({Product item, int tier, int interest, int difference, int order})>[];
  for (final item in candidates) {
    if (item.storeId != null && item.storeId != store ||
        !seen.add(item.id) ||
        item.available <= 0) {
      continue;
    }
    final other = _clean(item.name);
    final type = _family(other);
    final sameBrand = brand.isNotEmpty && brand == _clean(item.brand);
    final sameProduct = sameBrand && name.isNotEmpty && name == other;
    final otherSize =
        selected.unit != item.unit ||
        (num.tryParse(selected.netQuantity) ?? selected.netQuantity) !=
            (num.tryParse(item.netQuantity) ?? item.netQuantity);
    final sameType = family != null && type == family;
    final complementary =
        family != null &&
        type != null &&
        _companions.any(
          (group) => group.contains(family) && group.contains(type),
        );
    if (!sameProduct && !sameType && !complementary) continue;
    final difference = (selected.price - item.price).abs();
    final tier = sameProduct && otherSize
        ? 0
        : sameProduct || sameType && sameBrand
        ? 1
        : sameType && difference * 4 <= selected.price
        ? 2
        : sameType
        ? 3
        : sameBrand
        ? 4
        : 5;
    matches.add((
      item: item,
      tier: tier,
      interest: preferences[item.id] ?? 0,
      difference: difference,
      order: matches.length,
    ));
  }
  matches.sort((a, b) {
    if (a.tier != b.tier) return a.tier.compareTo(b.tier);
    if (a.interest != b.interest) return b.interest.compareTo(a.interest);
    if (a.difference != b.difference) {
      return a.difference.compareTo(b.difference);
    }
    return a.order.compareTo(b.order);
  });
  return [selected, ...matches.take(7).map((m) => m.item)];
}
