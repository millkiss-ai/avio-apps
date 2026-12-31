import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_dashboard_screen.dart';

/// Admin: create, edit, deactivate and reactivate coin packages.
class AdminPackagesTab extends StatefulWidget {
  const AdminPackagesTab({super.key});

  @override
  State<AdminPackagesTab> createState() => _AdminPackagesTabState();
}

class _AdminPackagesTabState extends State<AdminPackagesTab> {
  bool _loading = true;
  String? _error;
  String? _notice;
  String? _busyId;
  List<Map<String, dynamic>> _packages = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().adminListPackages();
      if (!mounted) return;
      setState(() {
        _packages = mapListOf(data['packages']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load coin packages.');
      });
    }
  }

  Future<void> _create() async {
    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _PackageDialog(),
    );
    if (payload == null || !mounted) return;
    setState(() {
      _busyId = '__create__';
      _error = null;
      _notice = null;
    });
    try {
      final data = await context.read<PulseApi>().adminCreatePackage(payload);
      if (!mounted) return;
      final saved = mapOf(data['package']);
      final name = stringOrNull(saved['name']) ?? stringOrNull(payload['name']) ?? 'Package';
      setState(() {
        _busyId = null;
        _notice = '$name created (${saved['totalCoins'] ?? payload['coins']} coins, ${saved['priceLabel'] ?? ''}).';
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$name package created.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = pulseErrorMessage(e, fallback: 'Could not create the package.');
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not create the package.'))),
      );
    }
  }

  Future<void> _edit(Map<String, dynamic> pkg) async {
    final id = stringOrNull(pkg['id']) ?? '';
    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PackageDialog(existing: pkg),
    );
    if (payload == null || !mounted) return;
    setState(() {
      _busyId = id;
      _error = null;
      _notice = null;
    });
    try {
      final update = {...payload}..remove('id');
      final data = await context.read<PulseApi>().adminUpdatePackage(id, update);
      if (!mounted) return;
      final saved = mapOf(data['package']);
      final name = stringOrNull(saved['name']) ?? id;
      final coinsLabel = saved['totalCoins'] ?? update['coins'];
      final priceLabel = saved['priceLabel'] ?? '';
      setState(() {
        _busyId = null;
        _notice = '$name saved ($coinsLabel coins, $priceLabel).';
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$name package saved.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = pulseErrorMessage(e, fallback: 'Could not update the package.');
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pulseErrorMessage(e, fallback: 'Could not update the package.'))),
      );
    }
  }

  Future<void> _setActive(Map<String, dynamic> pkg, bool active) async {
    final id = stringOrNull(pkg['id']) ?? '';
    if (id.isEmpty) return;
    if (!active) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Deactivate package?'),
          content: Text('"${pkg['name']}" will disappear from the coin store. Past purchases stay in transaction history.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Keep active')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Deactivate')),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }
    setState(() {
      _busyId = id;
      _error = null;
      _notice = null;
    });
    try {
      if (active) {
        await context.read<PulseApi>().adminUpdatePackage(id, {'active': true});
      } else {
        await context.read<PulseApi>().adminDeactivatePackage(id);
      }
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _notice = active ? 'Package $id reactivated.' : 'Package $id deactivated.';
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = pulseErrorMessage(e, fallback: 'Could not change the package status.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Coin packages', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: adminInk)),
              ),
              FilledButton.icon(
                key: const ValueKey('admin-package-create'),
                onPressed: _busyId == null ? _create : null,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New package'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Prices are in USD. Store packages are loaded live by the wallet store and purchase endpoints.',
            style: TextStyle(color: adminMuted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 10),
          if (_error != null) _PackageBanner(message: _error!, isError: true),
          if (_notice != null) _PackageBanner(message: _notice!, isError: false),
          if (_packages.isEmpty && _error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: FilledButton(onPressed: _load, child: const Text('Try again')),
              ),
            ),
          for (final pkg in _packages) ...[
            _PackageCard(
              pkg: pkg,
              busy: _busyId == stringOrNull(pkg['id']),
              onEdit: () => _edit(pkg),
              onToggleActive: () => _setActive(pkg, !boolOf(pkg['active'], fallback: true)),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.pkg, required this.busy, required this.onEdit, required this.onToggleActive});

  final Map<String, dynamic> pkg;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;

  @override
  Widget build(BuildContext context) {
    final active = boolOf(pkg['active'], fallback: true);
    final popular = boolOf(pkg['popular']);
    final coins = intOf(pkg['coins']);
    final bonus = intOf(pkg['bonusCoins']);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: active ? adminCardBorder : const Color(0xFFF3C6C1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${stringOrNull(pkg['name']) ?? stringOrNull(pkg['id']) ?? 'Package'}',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: adminInk),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: active ? const Color(0xFFEAF7EF) : const Color(0xFFFDECEA),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  active ? 'Active' : 'Inactive',
                  style: TextStyle(color: active ? const Color(0xFF1F8A5B) : const Color(0xFFD93025), fontWeight: FontWeight.w800, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${stringOrNull(pkg['id']) ?? ''} \u2022 id order ${intOf(pkg['sortOrder'])}${popular ? ' \u2022 popular' : ''}',
            style: const TextStyle(color: adminMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          Text(
            '${formatDiamonds(coins + bonus)} coins for ${stringOrNull(pkg['priceLabel']) ?? formatUsdCents(intOf(pkg['priceCents']))}'
            '${bonus > 0 ? '  (${formatDiamonds(coins)} + ${formatDiamonds(bonus)} bonus)' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: adminInk),
          ),
          if (stringOrNull(pkg['productId']) != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('Store product id: ${pkg['productId']}', style: const TextStyle(color: adminMuted, fontSize: 11.5)),
            ),
          if (stringOrNull(pkg['description']) != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(stringOrNull(pkg['description'])!, style: const TextStyle(color: adminMuted, fontSize: 12, height: 1.35)),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: ValueKey('admin-package-edit-${pkg['id']}'),
                  onPressed: busy ? null : onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Edit'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: ValueKey('admin-package-toggle-${pkg['id']}'),
                  onPressed: busy ? null : onToggleActive,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: active ? const Color(0xFFD93025) : const Color(0xFF1F8A5B),
                  ),
                  icon: busy
                      ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(active ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 17),
                  label: Text(active ? 'Deactivate' : 'Reactivate'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PackageDialog extends StatefulWidget {
  const _PackageDialog({this.existing});

  final Map<String, dynamic>? existing;

  @override
  State<_PackageDialog> createState() => _PackageDialogState();
}

class _PackageDialogState extends State<_PackageDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _id;
  late final TextEditingController _name;
  late final TextEditingController _coins;
  late final TextEditingController _bonus;
  late final TextEditingController _price;
  late final TextEditingController _productId;
  late final TextEditingController _description;
  late final TextEditingController _sortOrder;
  bool _popular = false;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _id = TextEditingController(text: stringOrNull(existing?['id']) ?? '');
    _name = TextEditingController(text: stringOrNull(existing?['name']) ?? '');
    _coins = TextEditingController(text: existing == null ? '' : '${intOf(existing['coins'])}');
    _bonus = TextEditingController(text: existing == null ? '0' : '${intOf(existing['bonusCoins'])}');
    final cents = existing == null ? 0 : intOf(existing['priceCents']);
    _price = TextEditingController(text: cents == 0 ? '' : (cents / 100).toStringAsFixed(2));
    _productId = TextEditingController(text: stringOrNull(existing?['productId']) ?? '');
    _description = TextEditingController(text: stringOrNull(existing?['description']) ?? '');
    _sortOrder = TextEditingController(text: existing == null ? '0' : '${intOf(existing['sortOrder'])}');
    _popular = boolOf(existing?['popular']);
    _active = boolOf(existing?['active'], fallback: true);
  }

  @override
  void dispose() {
    _id.dispose();
    _name.dispose();
    _coins.dispose();
    _bonus.dispose();
    _price.dispose();
    _productId.dispose();
    _description.dispose();
    _sortOrder.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final parsedPrice = double.tryParse(_price.text.trim());
    final parsedCoins = int.tryParse(_coins.text.trim());
    if (parsedPrice == null || parsedCoins == null) return;
    final priceCents = (parsedPrice * 100).round();
    final id = _id.text.trim().toLowerCase();
    final payload = <String, dynamic>{
      'id': id,
      'name': _name.text.trim(),
      'coins': parsedCoins,
      'bonusCoins': int.tryParse(_bonus.text.trim()) ?? 0,
      'priceCents': priceCents,
      'productId': _productId.text.trim().isEmpty ? 'pulse_coins_$id' : _productId.text.trim(),
      'description': _description.text.trim(),
      'popular': _popular,
      'active': _active,
      'sortOrder': int.tryParse(_sortOrder.text.trim()) ?? 0,
    };
    Navigator.of(context).pop(payload);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      title: Text(editing ? 'Edit package' : 'New coin package', style: const TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const ValueKey('package-dialog-id'),
                  controller: _id,
                  enabled: !editing,
                  decoration: const InputDecoration(
                    labelText: 'Package id',
                    helperText: 'Lowercase letters, numbers, underscores',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final v = (value ?? '').trim().toLowerCase();
                    if (!RegExp(r'^[a-z0-9_]{2,40}$').hasMatch(v)) return '2-40 lowercase letters, numbers or _';
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('package-dialog-name'),
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Display name', border: OutlineInputBorder()),
                  validator: (value) {
                    final v = (value ?? '').trim();
                    if (v.isEmpty || v.length > 60) return 'Name is required (max 60 characters)';
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const ValueKey('package-dialog-coins'),
                        controller: _coins,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'Coins', border: OutlineInputBorder()),
                        validator: (value) {
                          final n = int.tryParse((value ?? '').trim());
                          if (n == null || n < 1) return 'At least 1 coin';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        key: const ValueKey('package-dialog-bonus'),
                        controller: _bonus,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'Bonus coins', border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('package-dialog-price'),
                  controller: _price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?'))],
                  decoration: const InputDecoration(labelText: 'Price (USD)', prefixText: '\$ ', border: OutlineInputBorder()),
                  validator: (value) {
                    final parsed = double.tryParse((value ?? '').trim());
                    if (parsed == null || parsed <= 0) return 'Enter a USD price';
                    if ((parsed * 100).round() < 1) return 'Minimum price is \$0.01';
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('package-dialog-product-id'),
                  controller: _productId,
                  decoration: const InputDecoration(
                    labelText: 'Store product id (optional)',
                    helperText: 'Defaults to pulse_coins_<id>',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final v = (value ?? '').trim();
                    if (v.isEmpty) return null;
                    if (!RegExp(r'^[A-Za-z0-9_.-]{3,80}$').hasMatch(v)) return '3-80 letters, numbers, . _ -';
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('package-dialog-description'),
                  controller: _description,
                  maxLines: 2,
                  maxLength: 240,
                  decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder()),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _sortOrder,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'Sort order', border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text('Popular', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                            value: _popular,
                            onChanged: (v) => setState(() => _popular = v),
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text('Active', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                            value: _active,
                            onChanged: (v) => setState(() => _active = v),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('package-dialog-save'),
          onPressed: _submit,
          child: Text(editing ? 'Save changes' : 'Create package'),
        ),
      ],
    );
  }
}

class _PackageBanner extends StatelessWidget {
  const _PackageBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? const Color(0xFFD93025) : const Color(0xFF1F8A5B);
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(message, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.5, height: 1.35)),
    );
  }
}
