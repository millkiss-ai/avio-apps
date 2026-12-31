import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_dashboard_screen.dart';

/// Admin: edit live call/chat rates, diamond earn share, conversion, minimum
/// withdrawal, fee, withdrawals switch, KYC requirement and payout methods.
class AdminSettingsTab extends StatefulWidget {
  const AdminSettingsTab({super.key});

  @override
  State<AdminSettingsTab> createState() => _AdminSettingsTabState();
}

class _AdminSettingsTabState extends State<AdminSettingsTab> {
  final _formKey = GlobalKey<FormState>();
  final _chat = TextEditingController();
  final _voice = TextEditingController();
  final _video = TextEditingController();
  final _earnPercent = TextEditingController();
  final _perUsd = TextEditingController();
  final _minWithdraw = TextEditingController();
  final _feePercent = TextEditingController();
  final _payoutNote = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _notice;
  String? _researchNote;
  List<Map<String, dynamic>> _methodOptions = const [];
  Set<String> _payoutMethods = {};
  String? _updatedAt;

  bool _billingEnabled = true;
  bool _chatEnabled = true;
  bool _callEnabled = true;
  bool _giftEnabled = true;
  bool _withdrawalsEnabled = true;
  bool _requireKyc = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _chat.dispose();
    _voice.dispose();
    _video.dispose();
    _earnPercent.dispose();
    _perUsd.dispose();
    _minWithdraw.dispose();
    _feePercent.dispose();
    _payoutNote.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().adminGetSettings();
      if (!mounted) return;
      _apply(data);
      setState(() {
        _loading = false;
        _notice = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load economy settings.');
      });
    }
  }

  void _apply(Map<String, dynamic> data) {
    final settings = mapOf(data['settings']);
    _billingEnabled = boolOf(settings['billingEnabled'], fallback: true);
    _chatEnabled = boolOf(settings['chatBillingEnabled'], fallback: true);
    _callEnabled = boolOf(settings['callBillingEnabled'], fallback: true);
    _giftEnabled = boolOf(settings['giftEarningEnabled'], fallback: true);
    _withdrawalsEnabled = boolOf(settings['withdrawalsEnabled'], fallback: true);
    _requireKyc = boolOf(settings['requireKyc'], fallback: true);
    _chat.text = '${intOf(settings['chatRateCoins'])}';
    _voice.text = '${intOf(settings['voiceRateCoinsPerMinute'])}';
    _video.text = '${intOf(settings['videoRateCoinsPerMinute'])}';
    final earnBps = intOf(settings['diamondEarnBps']);
    _earnPercent.text = _trimNumber(earnBps / 100);
    _perUsd.text = '${intOf(settings['diamondsPerUsd'])}';
    _minWithdraw.text = '${intOf(settings['minWithdrawalDiamonds'])}';
    final feeBps = intOf(settings['withdrawalFeeBps']);
    _feePercent.text = _trimNumber(feeBps / 100);
    _payoutNote.text = stringOrNull(settings['payoutNote']) ?? '';
    final methods = settings['payoutMethods'];
    _payoutMethods = methods is List ? methods.map((e) => '$e').toSet() : <String>{};
    _methodOptions = mapListOf(data['payoutMethodOptions']);
    _researchNote = stringOrNull(data['researchNote']);
    _updatedAt = stringOrNull(data['updatedAt']);
  }

  String _trimNumber(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  int? _parseInt(TextEditingController controller) => int.tryParse(controller.text.trim());

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final chat = _parseInt(_chat);
    final voice = _parseInt(_voice);
    final video = _parseInt(_video);
    final perUsd = _parseInt(_perUsd);
    final minWithdraw = _parseInt(_minWithdraw);
    final earnPercent = double.tryParse(_earnPercent.text.trim());
    final feePercent = double.tryParse(_feePercent.text.trim());
    if (chat == null || voice == null || video == null || perUsd == null || minWithdraw == null || earnPercent == null || feePercent == null) {
      setState(() => _error = 'Please enter valid numbers in every rate field before saving.');
      return;
    }
    if (_payoutMethods.isEmpty) {
      setState(() => _error = 'Select at least one payout method.');
      return;
    }
    final earnBps = (earnPercent * 100).round().clamp(0, 10000);
    final feeBps = (feePercent * 100).round().clamp(0, 5000);
    setState(() {
      _saving = true;
      _error = null;
      _notice = null;
    });
    try {
      final data = await context.read<PulseApi>().adminUpdateSettings({
        'billingEnabled': _billingEnabled,
        'chatBillingEnabled': _chatEnabled,
        'callBillingEnabled': _callEnabled,
        'giftEarningEnabled': _giftEnabled,
        'withdrawalsEnabled': _withdrawalsEnabled,
        'requireKyc': _requireKyc,
        'chatRateCoins': chat,
        'voiceRateCoinsPerMinute': voice,
        'videoRateCoinsPerMinute': video,
        'diamondEarnBps': earnBps,
        'diamondsPerUsd': perUsd,
        'minWithdrawalDiamonds': minWithdraw,
        'withdrawalFeeBps': feeBps,
        'payoutMethods': _payoutMethods.toList(),
        'payoutNote': _payoutNote.text.trim(),
      });
      if (!mounted) return;
      _apply({...data, 'payoutMethodOptions': _methodOptions, 'researchNote': _researchNote});
      setState(() {
        _saving = false;
        _notice = 'Economy settings saved. New chats, calls, gifts and withdrawals use these values immediately.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Economy settings saved.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = pulseErrorMessage(e, fallback: 'Could not save economy settings.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _chat.text.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: adminInk, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          if (_error != null) _Banner(message: _error!, isError: true),
          if (_notice != null) _Banner(message: _notice!, isError: false),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Card(
                  title: 'Billing switches',
                  child: Column(
                    children: [
                      _Toggle(
                        key: const ValueKey('admin-setting-billing'),
                        label: 'Paid interactions enabled',
                        caption: 'Master switch for chat, call and gift economy billing.',
                        value: _billingEnabled,
                        onChanged: (value) => setState(() => _billingEnabled = value),
                      ),
                      _Toggle(
                        key: const ValueKey('admin-setting-chat'),
                        label: 'Charge private chat messages',
                        caption: 'Men pay the chat rate per message to women (women message free).',
                        value: _chatEnabled,
                        onChanged: (value) => setState(() => _chatEnabled = value),
                      ),
                      _Toggle(
                        key: const ValueKey('admin-setting-call'),
                        label: 'Charge voice & video calls',
                        caption: 'Men pay per started minute; women earn diamonds.',
                        value: _callEnabled,
                        onChanged: (value) => setState(() => _callEnabled = value),
                      ),
                      _Toggle(
                        key: const ValueKey('admin-setting-gift'),
                        label: 'Credit diamonds for gifts',
                        caption: 'Gifts from men to women credit diamonds instead of coins.',
                        value: _giftEnabled,
                        onChanged: (value) => setState(() => _giftEnabled = value),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _Card(
                  title: 'Rates (coins)',
                  child: Column(
                    children: [
                      _NumberField(
                        key: const ValueKey('admin-chat-rate'),
                        controller: _chat,
                        label: 'Chat message rate (coins)',
                        min: 1,
                        max: 1000000,
                      ),
                      const SizedBox(height: 10),
                      _NumberField(
                        key: const ValueKey('admin-voice-rate'),
                        controller: _voice,
                        label: 'Voice call rate (coins / minute)',
                        min: 1,
                        max: 10000000,
                      ),
                      const SizedBox(height: 10),
                      _NumberField(
                        key: const ValueKey('admin-video-rate'),
                        controller: _video,
                        label: 'Video call rate (coins / minute)',
                        min: 1,
                        max: 10000000,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _Card(
                  title: 'Diamond earnings & payouts',
                  child: Column(
                    children: [
                      _DecimalField(
                        key: const ValueKey('admin-earn-percent'),
                        controller: _earnPercent,
                        label: 'Woman diamond earn share (%)',
                        helper: 'Share of each spent coin credited to the woman as diamonds (0\u2013100%).',
                        max: 100,
                      ),
                      const SizedBox(height: 10),
                      _NumberField(
                        key: const ValueKey('admin-diamonds-per-usd'),
                        controller: _perUsd,
                        label: 'Diamonds per \$1 USD',
                        min: 1,
                        max: 1000000000,
                      ),
                      const SizedBox(height: 10),
                      _NumberField(
                        key: const ValueKey('admin-min-withdraw'),
                        controller: _minWithdraw,
                        label: 'Minimum withdrawal (diamonds)',
                        min: 1,
                        max: 1000000000,
                      ),
                      const SizedBox(height: 10),
                      _DecimalField(
                        key: const ValueKey('admin-fee-percent'),
                        controller: _feePercent,
                        label: 'Withdrawal fee (%)',
                        helper: 'Deducted from requested diamonds. Use 0 for no fee.',
                        max: 100,
                      ),
                      const SizedBox(height: 4),
                      _Toggle(
                        key: const ValueKey('admin-setting-withdrawals'),
                        label: 'Withdrawals enabled',
                        caption: 'When off, women keep earning diamonds but cannot request payouts.',
                        value: _withdrawalsEnabled,
                        onChanged: (value) => setState(() => _withdrawalsEnabled = value),
                      ),
                      _Toggle(
                        key: const ValueKey('admin-setting-kyc'),
                        label: 'Require identity verification (KYC)',
                        caption: 'Women must have an approved KYC submission before withdrawing.',
                        value: _requireKyc,
                        onChanged: (value) => setState(() => _requireKyc = value),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _Card(
                  title: 'Payout methods',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final option in _methodOptions)
                        CheckboxListTile(
                          key: ValueKey('admin-payout-method-${option['id']}'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _payoutMethods.contains(option['id']),
                          title: Text(
                            stringOrNull(option['label']) ?? stringOrNull(option['id']) ?? 'Method',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          onChanged: (checked) {
                            setState(() {
                              final id = stringOrNull(option['id']);
                              if (id == null) return;
                              if (checked == true) {
                                _payoutMethods.add(id);
                              } else {
                                _payoutMethods.remove(id);
                              }
                            });
                          },
                        ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const ValueKey('admin-payout-note'),
                        controller: _payoutNote,
                        maxLines: 3,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          labelText: 'Payout note shown to women',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey('admin-settings-save'),
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: _saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.save_outlined, size: 19),
                  label: Text(_saving ? 'Saving…' : 'Save economy settings', style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
                if (_updatedAt != null) ...[
                  const SizedBox(height: 8),
                  Text('Last updated ${formatEconomyDate(_updatedAt)}', style: const TextStyle(color: adminMuted, fontSize: 11.5)),
                ],
              ],
            ),
          ),
          if (_researchNote != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFF0D9A8)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.public_rounded, size: 18, color: Color(0xFF8A5A00)),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text('SOYO research note (verified vs unverified)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Color(0xFF6B4A00))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(_researchNote!, style: const TextStyle(color: Color(0xFF6B4A00), fontSize: 12, height: 1.45)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: adminCardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: adminInk)),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({super.key, required this.label, required this.caption, required this.value, required this.onChanged});

  final String label;
  final String caption;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: value,
      onChanged: onChanged,
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: adminInk)),
      subtitle: Text(caption, style: const TextStyle(color: adminMuted, fontSize: 11.5, height: 1.35)),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({super.key, required this.controller, required this.label, required this.min, required this.max});

  final TextEditingController controller;
  final String label;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
      validator: (value) {
        final parsed = int.tryParse((value ?? '').trim());
        if (parsed == null) return 'Enter a whole number';
        if (parsed < min || parsed > max) return 'Must be between $min and $max';
        return null;
      },
    );
  }
}

class _DecimalField extends StatelessWidget {
  const _DecimalField({super.key, required this.controller, required this.label, required this.max, this.helper});

  final TextEditingController controller;
  final String label;
  final double max;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,6}(\.\d{0,2})?'))],
      decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 2, border: const OutlineInputBorder(), isDense: true),
      validator: (value) {
        final parsed = double.tryParse((value ?? '').trim());
        if (parsed == null) return 'Enter a number';
        if (parsed < 0 || parsed > max) return 'Must be between 0 and ${max == max.roundToDouble() ? max.round() : max}';
        return null;
      },
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.message, required this.isError});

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
