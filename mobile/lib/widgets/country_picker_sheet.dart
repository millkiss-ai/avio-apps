import 'package:flutter/material.dart';

import '../utils/countries.dart';

const _primary = Color(0xFF6C63FF);
const _muted = Color(0xFF777C86);
const _border = Color(0xFFE6E8EF);

/// Opens the searchable, continent-grouped country picker used by registration,
/// profile setup and edit profile.
Future<Country?> showCountryPicker(
  BuildContext context, {
  List<Country> countries = allCountries,
  String? selectedCode,
  String title = 'Select country',
}) {
  return showModalBottomSheet<Country>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => CountryPickerSheet(
      countries: countries,
      selectedCode: selectedCode,
      title: title,
    ),
  );
}

Country? _resolveCountry(List<Country> countries, String? value) {
  final normalized = value?.trim().toLowerCase();
  if (normalized == null || normalized.isEmpty) return null;
  for (final country in countries) {
    if (country.code.toLowerCase() == normalized || country.name.toLowerCase() == normalized) {
      return country;
    }
  }
  return null;
}

/// Tappable form field that opens the worldwide country picker. `value` may be
/// either an ISO code or a full country name (registration stores names and
/// edit profile stores codes).
class CountryPickerField extends StatelessWidget {
  const CountryPickerField({
    super.key,
    required this.value,
    required this.onSelected,
    this.countries = allCountries,
    this.label = 'Country',
    this.hint = 'Select country',
    this.enabled = true,
  });

  final String? value;
  final ValueChanged<Country> onSelected;
  final List<Country> countries;
  final String label;
  final String hint;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final selected =
        _resolveCountry(countries, value) ?? countryByCode(value) ?? countryByName(value);
    final raw = value?.trim() ?? '';
    final display = selected?.name ?? (raw.isNotEmpty ? raw : hint);
    final continents = {...countries.map((c) => c.continent)}.length;
    final helper = selected == null
        ? '${countries.length} countries \u2022 $continents continents \u2022 tap to choose'
        : '${selected.continent} \u2022 ${selected.code} \u2022 tap to change';
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: enabled
          ? () async {
              final picked = await showCountryPicker(
                context,
                countries: countries,
                selectedCode: selected?.code,
                title: label == 'Country' ? 'Select country' : label,
              );
              if (picked != null) onSelected(picked);
            }
          : null,
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          enabled: enabled,
          suffixIcon: const Icon(Icons.expand_more_rounded),
          helperText: helper,
          helperMaxLines: 2,
        ),
        child: Text(
          display,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: enabled ? null : Colors.grey.shade600,
          ),
        ),
      ),
    );
  }
}

class CountryPickerSheet extends StatefulWidget {
  const CountryPickerSheet({
    super.key,
    this.countries = allCountries,
    this.selectedCode,
    this.title = 'Select country',
  });

  final List<Country> countries;
  final String? selectedCode;
  final String title;

  @override
  State<CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<CountryPickerSheet> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<String> get _continents {
    final present = widget.countries.map((c) => c.continent).toSet();
    final ordered = <String>[
      for (final name in countryContinents)
        if (present.remove(name)) name,
      ...present,
    ];
    return ordered;
  }

  List<Country> get _matches {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return widget.countries;
    return widget.countries
        .where(
          (c) =>
              c.name.toLowerCase().contains(query) ||
              c.code.toLowerCase().contains(query) ||
              c.continent.toLowerCase().contains(query),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = media.size.height * 0.88;
    final matches = _matches;
    final continents = _continents;
    final queryActive = _query.trim().isNotEmpty;

    // Each row is either a continent header (Map) or a country tile (Country).
    final rows = <Object>[];
    if (queryActive) {
      for (final country in matches) {
        rows.add(country);
      }
    } else {
      for (final continent in continents) {
        final list = widget.countries.where((c) => c.continent == continent).toList(growable: false);
        rows.add({'name': continent, 'count': list.length});
        rows.addAll(list);
      }
    }

    return SizedBox(
      height: height,
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: _border,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        key: const ValueKey('country-picker-title'),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.countries.length} countries \u2022 ${continents.length} continents \u2022 worldwide',
                        style: const TextStyle(color: _muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('country-picker-close'),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
            child: TextField(
              key: const ValueKey('country-search'),
              controller: _search,
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search country or continent',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: queryActive
                    ? IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFFF6F7FB),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _primary, width: 1.4),
                ),
              ),
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No countries match "${_query.trim()}".',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: _muted, fontWeight: FontWeight.w600),
                      ),
                    ),
                  )
                : ListView.builder(
                    key: const ValueKey('country-picker-list'),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.only(bottom: 18),
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      if (row is Map) {
                        return Container(
                          width: double.infinity,
                          color: const Color(0xFFF6F7FB),
                          padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${row['name']}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.3,
                                    color: Color(0xFF4C5160),
                                  ),
                                ),
                              ),
                              Text(
                                '${row['count']} countries',
                                style: const TextStyle(color: _muted, fontSize: 11.5, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        );
                      }
                      final country = row as Country;
                      final selected = widget.selectedCode?.toUpperCase() == country.code;
                      return ListTile(
                        key: ValueKey('country-option-${country.code}'),
                        dense: true,
                        onTap: () => Navigator.of(context).pop(country),
                        leading: Container(
                          width: 38,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5F4FF),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFDCD8FF)),
                          ),
                          child: Text(
                            country.code,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: _primary),
                          ),
                        ),
                        title: Text(
                          country.name,
                          style: TextStyle(fontWeight: selected ? FontWeight.w900 : FontWeight.w600, fontSize: 14.5),
                        ),
                        subtitle: queryActive
                            ? Text(country.continent, style: const TextStyle(color: _muted, fontSize: 11.5))
                            : null,
                        trailing: selected
                            ? const Icon(Icons.check_circle_rounded, color: _primary, size: 20)
                            : null,
                      );
                    },
                  ),
          ),
        ],
        ),
      ),
    );
  }
}
