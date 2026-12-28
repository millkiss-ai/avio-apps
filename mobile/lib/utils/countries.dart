/// Worldwide country catalogue used by registration, profile setup, edit
/// profile and wallet payment coverage.
///
/// Mirrors `backend/src/profile/profile.constants.ts`: all 195 countries
/// (193 UN member states plus Palestine and Vatican City) grouped across six
/// continents in UN geoscheme order.
class Country {
  const Country({required this.code, required this.name, required this.continent});

  /// ISO 3166-1 alpha-2 code.
  final String code;
  final String name;
  final String continent;

  String get label => '$name ($code)';
}

const List<String> countryContinents = [
  'Africa',
  'Asia',
  'Europe',
  'North America',
  'South America',
  'Oceania',
];

const List<Country> allCountries = [
  // Africa (54)
  Country(code: 'DZ', name: 'Algeria', continent: 'Africa'),
  Country(code: 'AO', name: 'Angola', continent: 'Africa'),
  Country(code: 'BJ', name: 'Benin', continent: 'Africa'),
  Country(code: 'BW', name: 'Botswana', continent: 'Africa'),
  Country(code: 'BF', name: 'Burkina Faso', continent: 'Africa'),
  Country(code: 'BI', name: 'Burundi', continent: 'Africa'),
  Country(code: 'CV', name: 'Cabo Verde', continent: 'Africa'),
  Country(code: 'CM', name: 'Cameroon', continent: 'Africa'),
  Country(code: 'CF', name: 'Central African Republic', continent: 'Africa'),
  Country(code: 'TD', name: 'Chad', continent: 'Africa'),
  Country(code: 'KM', name: 'Comoros', continent: 'Africa'),
  Country(code: 'CG', name: 'Republic of the Congo', continent: 'Africa'),
  Country(code: 'CD', name: 'Democratic Republic of the Congo', continent: 'Africa'),
  Country(code: 'CI', name: "Côte d'Ivoire", continent: 'Africa'),
  Country(code: 'DJ', name: 'Djibouti', continent: 'Africa'),
  Country(code: 'EG', name: 'Egypt', continent: 'Africa'),
  Country(code: 'GQ', name: 'Equatorial Guinea', continent: 'Africa'),
  Country(code: 'ER', name: 'Eritrea', continent: 'Africa'),
  Country(code: 'SZ', name: 'Eswatini', continent: 'Africa'),
  Country(code: 'ET', name: 'Ethiopia', continent: 'Africa'),
  Country(code: 'GA', name: 'Gabon', continent: 'Africa'),
  Country(code: 'GM', name: 'Gambia', continent: 'Africa'),
  Country(code: 'GH', name: 'Ghana', continent: 'Africa'),
  Country(code: 'GN', name: 'Guinea', continent: 'Africa'),
  Country(code: 'GW', name: 'Guinea-Bissau', continent: 'Africa'),
  Country(code: 'KE', name: 'Kenya', continent: 'Africa'),
  Country(code: 'LS', name: 'Lesotho', continent: 'Africa'),
  Country(code: 'LR', name: 'Liberia', continent: 'Africa'),
  Country(code: 'LY', name: 'Libya', continent: 'Africa'),
  Country(code: 'MG', name: 'Madagascar', continent: 'Africa'),
  Country(code: 'MW', name: 'Malawi', continent: 'Africa'),
  Country(code: 'ML', name: 'Mali', continent: 'Africa'),
  Country(code: 'MR', name: 'Mauritania', continent: 'Africa'),
  Country(code: 'MU', name: 'Mauritius', continent: 'Africa'),
  Country(code: 'MA', name: 'Morocco', continent: 'Africa'),
  Country(code: 'MZ', name: 'Mozambique', continent: 'Africa'),
  Country(code: 'NA', name: 'Namibia', continent: 'Africa'),
  Country(code: 'NE', name: 'Niger', continent: 'Africa'),
  Country(code: 'NG', name: 'Nigeria', continent: 'Africa'),
  Country(code: 'RW', name: 'Rwanda', continent: 'Africa'),
  Country(code: 'ST', name: 'São Tomé and Príncipe', continent: 'Africa'),
  Country(code: 'SN', name: 'Senegal', continent: 'Africa'),
  Country(code: 'SC', name: 'Seychelles', continent: 'Africa'),
  Country(code: 'SL', name: 'Sierra Leone', continent: 'Africa'),
  Country(code: 'SO', name: 'Somalia', continent: 'Africa'),
  Country(code: 'ZA', name: 'South Africa', continent: 'Africa'),
  Country(code: 'SS', name: 'South Sudan', continent: 'Africa'),
  Country(code: 'SD', name: 'Sudan', continent: 'Africa'),
  Country(code: 'TZ', name: 'Tanzania', continent: 'Africa'),
  Country(code: 'TG', name: 'Togo', continent: 'Africa'),
  Country(code: 'TN', name: 'Tunisia', continent: 'Africa'),
  Country(code: 'UG', name: 'Uganda', continent: 'Africa'),
  Country(code: 'ZM', name: 'Zambia', continent: 'Africa'),
  Country(code: 'ZW', name: 'Zimbabwe', continent: 'Africa'),
  // Asia (48)
  Country(code: 'AF', name: 'Afghanistan', continent: 'Asia'),
  Country(code: 'AM', name: 'Armenia', continent: 'Asia'),
  Country(code: 'AZ', name: 'Azerbaijan', continent: 'Asia'),
  Country(code: 'BH', name: 'Bahrain', continent: 'Asia'),
  Country(code: 'BD', name: 'Bangladesh', continent: 'Asia'),
  Country(code: 'BT', name: 'Bhutan', continent: 'Asia'),
  Country(code: 'BN', name: 'Brunei', continent: 'Asia'),
  Country(code: 'KH', name: 'Cambodia', continent: 'Asia'),
  Country(code: 'CN', name: 'China', continent: 'Asia'),
  Country(code: 'CY', name: 'Cyprus', continent: 'Asia'),
  Country(code: 'GE', name: 'Georgia', continent: 'Asia'),
  Country(code: 'IN', name: 'India', continent: 'Asia'),
  Country(code: 'ID', name: 'Indonesia', continent: 'Asia'),
  Country(code: 'IR', name: 'Iran', continent: 'Asia'),
  Country(code: 'IQ', name: 'Iraq', continent: 'Asia'),
  Country(code: 'IL', name: 'Israel', continent: 'Asia'),
  Country(code: 'JP', name: 'Japan', continent: 'Asia'),
  Country(code: 'JO', name: 'Jordan', continent: 'Asia'),
  Country(code: 'KZ', name: 'Kazakhstan', continent: 'Asia'),
  Country(code: 'KW', name: 'Kuwait', continent: 'Asia'),
  Country(code: 'KG', name: 'Kyrgyzstan', continent: 'Asia'),
  Country(code: 'LA', name: 'Laos', continent: 'Asia'),
  Country(code: 'LB', name: 'Lebanon', continent: 'Asia'),
  Country(code: 'MY', name: 'Malaysia', continent: 'Asia'),
  Country(code: 'MV', name: 'Maldives', continent: 'Asia'),
  Country(code: 'MN', name: 'Mongolia', continent: 'Asia'),
  Country(code: 'MM', name: 'Myanmar', continent: 'Asia'),
  Country(code: 'NP', name: 'Nepal', continent: 'Asia'),
  Country(code: 'KP', name: 'North Korea', continent: 'Asia'),
  Country(code: 'OM', name: 'Oman', continent: 'Asia'),
  Country(code: 'PK', name: 'Pakistan', continent: 'Asia'),
  Country(code: 'PS', name: 'Palestine', continent: 'Asia'),
  Country(code: 'PH', name: 'Philippines', continent: 'Asia'),
  Country(code: 'QA', name: 'Qatar', continent: 'Asia'),
  Country(code: 'SA', name: 'Saudi Arabia', continent: 'Asia'),
  Country(code: 'SG', name: 'Singapore', continent: 'Asia'),
  Country(code: 'KR', name: 'South Korea', continent: 'Asia'),
  Country(code: 'LK', name: 'Sri Lanka', continent: 'Asia'),
  Country(code: 'SY', name: 'Syria', continent: 'Asia'),
  Country(code: 'TJ', name: 'Tajikistan', continent: 'Asia'),
  Country(code: 'TH', name: 'Thailand', continent: 'Asia'),
  Country(code: 'TL', name: 'Timor-Leste', continent: 'Asia'),
  Country(code: 'TR', name: 'Turkey', continent: 'Asia'),
  Country(code: 'TM', name: 'Turkmenistan', continent: 'Asia'),
  Country(code: 'AE', name: 'United Arab Emirates', continent: 'Asia'),
  Country(code: 'UZ', name: 'Uzbekistan', continent: 'Asia'),
  Country(code: 'VN', name: 'Vietnam', continent: 'Asia'),
  Country(code: 'YE', name: 'Yemen', continent: 'Asia'),
  // Europe (44)
  Country(code: 'AL', name: 'Albania', continent: 'Europe'),
  Country(code: 'AD', name: 'Andorra', continent: 'Europe'),
  Country(code: 'AT', name: 'Austria', continent: 'Europe'),
  Country(code: 'BY', name: 'Belarus', continent: 'Europe'),
  Country(code: 'BE', name: 'Belgium', continent: 'Europe'),
  Country(code: 'BA', name: 'Bosnia and Herzegovina', continent: 'Europe'),
  Country(code: 'BG', name: 'Bulgaria', continent: 'Europe'),
  Country(code: 'HR', name: 'Croatia', continent: 'Europe'),
  Country(code: 'CZ', name: 'Czechia', continent: 'Europe'),
  Country(code: 'DK', name: 'Denmark', continent: 'Europe'),
  Country(code: 'EE', name: 'Estonia', continent: 'Europe'),
  Country(code: 'FI', name: 'Finland', continent: 'Europe'),
  Country(code: 'FR', name: 'France', continent: 'Europe'),
  Country(code: 'DE', name: 'Germany', continent: 'Europe'),
  Country(code: 'GR', name: 'Greece', continent: 'Europe'),
  Country(code: 'HU', name: 'Hungary', continent: 'Europe'),
  Country(code: 'IS', name: 'Iceland', continent: 'Europe'),
  Country(code: 'IE', name: 'Ireland', continent: 'Europe'),
  Country(code: 'IT', name: 'Italy', continent: 'Europe'),
  Country(code: 'LV', name: 'Latvia', continent: 'Europe'),
  Country(code: 'LI', name: 'Liechtenstein', continent: 'Europe'),
  Country(code: 'LT', name: 'Lithuania', continent: 'Europe'),
  Country(code: 'LU', name: 'Luxembourg', continent: 'Europe'),
  Country(code: 'MT', name: 'Malta', continent: 'Europe'),
  Country(code: 'MD', name: 'Moldova', continent: 'Europe'),
  Country(code: 'MC', name: 'Monaco', continent: 'Europe'),
  Country(code: 'ME', name: 'Montenegro', continent: 'Europe'),
  Country(code: 'NL', name: 'Netherlands', continent: 'Europe'),
  Country(code: 'MK', name: 'North Macedonia', continent: 'Europe'),
  Country(code: 'NO', name: 'Norway', continent: 'Europe'),
  Country(code: 'PL', name: 'Poland', continent: 'Europe'),
  Country(code: 'PT', name: 'Portugal', continent: 'Europe'),
  Country(code: 'RO', name: 'Romania', continent: 'Europe'),
  Country(code: 'RU', name: 'Russia', continent: 'Europe'),
  Country(code: 'SM', name: 'San Marino', continent: 'Europe'),
  Country(code: 'RS', name: 'Serbia', continent: 'Europe'),
  Country(code: 'SK', name: 'Slovakia', continent: 'Europe'),
  Country(code: 'SI', name: 'Slovenia', continent: 'Europe'),
  Country(code: 'ES', name: 'Spain', continent: 'Europe'),
  Country(code: 'SE', name: 'Sweden', continent: 'Europe'),
  Country(code: 'CH', name: 'Switzerland', continent: 'Europe'),
  Country(code: 'UA', name: 'Ukraine', continent: 'Europe'),
  Country(code: 'GB', name: 'United Kingdom', continent: 'Europe'),
  Country(code: 'VA', name: 'Vatican City', continent: 'Europe'),
  // North America (23)
  Country(code: 'AG', name: 'Antigua and Barbuda', continent: 'North America'),
  Country(code: 'BS', name: 'Bahamas', continent: 'North America'),
  Country(code: 'BB', name: 'Barbados', continent: 'North America'),
  Country(code: 'BZ', name: 'Belize', continent: 'North America'),
  Country(code: 'CA', name: 'Canada', continent: 'North America'),
  Country(code: 'CR', name: 'Costa Rica', continent: 'North America'),
  Country(code: 'CU', name: 'Cuba', continent: 'North America'),
  Country(code: 'DM', name: 'Dominica', continent: 'North America'),
  Country(code: 'DO', name: 'Dominican Republic', continent: 'North America'),
  Country(code: 'SV', name: 'El Salvador', continent: 'North America'),
  Country(code: 'GD', name: 'Grenada', continent: 'North America'),
  Country(code: 'GT', name: 'Guatemala', continent: 'North America'),
  Country(code: 'HT', name: 'Haiti', continent: 'North America'),
  Country(code: 'HN', name: 'Honduras', continent: 'North America'),
  Country(code: 'JM', name: 'Jamaica', continent: 'North America'),
  Country(code: 'MX', name: 'Mexico', continent: 'North America'),
  Country(code: 'NI', name: 'Nicaragua', continent: 'North America'),
  Country(code: 'PA', name: 'Panama', continent: 'North America'),
  Country(code: 'KN', name: 'Saint Kitts and Nevis', continent: 'North America'),
  Country(code: 'LC', name: 'Saint Lucia', continent: 'North America'),
  Country(code: 'VC', name: 'Saint Vincent and the Grenadines', continent: 'North America'),
  Country(code: 'TT', name: 'Trinidad and Tobago', continent: 'North America'),
  Country(code: 'US', name: 'United States', continent: 'North America'),
  // South America (12)
  Country(code: 'AR', name: 'Argentina', continent: 'South America'),
  Country(code: 'BO', name: 'Bolivia', continent: 'South America'),
  Country(code: 'BR', name: 'Brazil', continent: 'South America'),
  Country(code: 'CL', name: 'Chile', continent: 'South America'),
  Country(code: 'CO', name: 'Colombia', continent: 'South America'),
  Country(code: 'EC', name: 'Ecuador', continent: 'South America'),
  Country(code: 'GY', name: 'Guyana', continent: 'South America'),
  Country(code: 'PY', name: 'Paraguay', continent: 'South America'),
  Country(code: 'PE', name: 'Peru', continent: 'South America'),
  Country(code: 'SR', name: 'Suriname', continent: 'South America'),
  Country(code: 'UY', name: 'Uruguay', continent: 'South America'),
  Country(code: 'VE', name: 'Venezuela', continent: 'South America'),
  // Oceania (14)
  Country(code: 'AU', name: 'Australia', continent: 'Oceania'),
  Country(code: 'FJ', name: 'Fiji', continent: 'Oceania'),
  Country(code: 'KI', name: 'Kiribati', continent: 'Oceania'),
  Country(code: 'MH', name: 'Marshall Islands', continent: 'Oceania'),
  Country(code: 'FM', name: 'Micronesia', continent: 'Oceania'),
  Country(code: 'NR', name: 'Nauru', continent: 'Oceania'),
  Country(code: 'NZ', name: 'New Zealand', continent: 'Oceania'),
  Country(code: 'PW', name: 'Palau', continent: 'Oceania'),
  Country(code: 'PG', name: 'Papua New Guinea', continent: 'Oceania'),
  Country(code: 'WS', name: 'Samoa', continent: 'Oceania'),
  Country(code: 'SB', name: 'Solomon Islands', continent: 'Oceania'),
  Country(code: 'TO', name: 'Tonga', continent: 'Oceania'),
  Country(code: 'TV', name: 'Tuvalu', continent: 'Oceania'),
  Country(code: 'VU', name: 'Vanuatu', continent: 'Oceania'),
];

Country? countryByCode(String? code) {
  final normalized = code?.trim().toUpperCase();
  if (normalized == null || normalized.isEmpty) return null;
  for (final country in allCountries) {
    if (country.code == normalized) return country;
  }
  return null;
}

Country? countryByName(String? name) {
  final normalized = name?.trim().toLowerCase();
  if (normalized == null || normalized.isEmpty) return null;
  for (final country in allCountries) {
    if (country.name.toLowerCase() == normalized) return country;
  }
  return null;
}

/// Resolves a server-provided country map (code/name) against the local
/// worldwide list so older servers without `continent` still group correctly.
Country? countryFromMap(Map<String, dynamic> map) {
  final code = (map['code'] ?? '').toString().trim().toUpperCase();
  final local = countryByCode(code) ?? countryByName((map['name'] ?? '').toString());
  final name = (map['name'] ?? local?.name ?? code).toString().trim();
  final continent = (map['continent'] ?? local?.continent ?? '').toString().trim();
  if (name.isEmpty && code.isEmpty) return null;
  return Country(
    code: code.isNotEmpty ? code : (local?.code ?? ''),
    name: name.isNotEmpty ? name : (local?.name ?? ''),
    continent: continent.isNotEmpty ? continent : (local?.continent ?? 'Other'),
  );
}

List<Country> countriesInContinent(String continent, [List<Country> source = allCountries]) {
  return source.where((country) => country.continent == continent).toList(growable: false);
}

/// Groups flat server country maps (`{ code, name, continent }`) into ordered
/// continent buckets: `[{ name, countries: [...] }, ...]`.
List<Map<String, dynamic>> groupCountriesByContinent(List<Map<String, dynamic>> countries) {
  final groups = <String, List<Map<String, dynamic>>>{};
  for (final raw in countries) {
    final country = countryFromMap(raw);
    if (country == null) continue;
    groups.putIfAbsent(country.continent, () => []).add({
      ...raw,
      'code': country.code,
      'name': country.name,
      'continent': country.continent,
    });
  }
  final ordered = <Map<String, dynamic>>[];
  final seen = <String>{};
  for (final continent in [...countryContinents, 'Other']) {
    final list = groups.remove(continent);
    if (list == null || list.isEmpty) continue;
    seen.add(continent);
    ordered.add({'name': continent, 'countries': list});
  }
  for (final entry in groups.entries) {
    if (seen.contains(entry.key) || entry.value.isEmpty) continue;
    ordered.add({'name': entry.key, 'countries': entry.value});
  }
  return ordered;
}
