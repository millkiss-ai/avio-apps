import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/economy_helpers.dart';
import 'kyc_screen.dart';

const _pageBg = Color(0xFFF2F7FC);
const _cardBorder = Color(0xFFE2ECF6);
const _ink = Color(0xFF142133);
const _muted = Color(0xFF777C86);

/// Requests a diamond withdrawal. Shows the live conversion, fee and minimum
/// from the server; the backend recalculates and snapshots everything on submit.
class WithdrawScreen extends StatefulWidget {
  const WithdrawScreen({super.key, required this.dashboard});

  final Map<String, dynamic> dashboard;

  @override
  State<WithdrawScreen> createState() => _WithdrawScreenState();
}

class _WithdrawScreenState extends State<WithdrawScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _diamonds;
  final _accountName = TextEditingController();
  final _accountNumber = TextEditingController();
  final _bankName = TextEditingController();
  final _note = TextEditingController();

  String _method = '';
  bool _submitting = false;
  String? _error;
  String _idempotencyKey = '';
  String _keySignature = '';

  @override
  void initState() {
    super.initState();
    final wallet = mapOf(widget.dashboard['wallet']);
    final conversion = mapOf(widget.dashboard['conversion']);
    final rules = mapOf(widget.dashboard['rules']);
    final methods = mapListOf(rules['payoutMethods']);
    final balance = intOf(wallet['balance']);
    final minimum = intOf(conversion['minWithdrawalDiamonds'], fallback: 1);
    _diamonds = TextEditingController(text: (balance >= minimum ? minimum : balance).toString());
    if (methods.isNotEmpty) _method = stringOrNull(methods.first['id']) ?? '';
    _accountName.text = stringOrNull(widget.dashboard['kyc'] is Map ? mapOf(widget.dashboard['kyc'])['legalName'] : null) ?? '';
  }

  @override
  void dispose() {
    _diamonds.dispose();
    _accountName.dispose();
    _accountNumber.dispose();
    _bankName.dispose();
    _note.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _methods() {
    return mapListOf(mapOf(widget.dashboard['rules'])['payoutMethods']);
  }

  Map<String, dynamic> _selectedMethod() {
    final methods = _methods();
    for (final method in methods) {
      if (stringOrNull(method['id']) == _method) return method;
    }
    return methods.isNotEmpty ? methods.first : <String, dynamic>{};
  }

  String _signature() {
    return [
      _method,
      _diamonds.text.trim(),
      _accountName.text.trim(),
      _accountNumber.text.trim(),
      _bankName.text.trim(),
      _note.text.trim(),
    ].join('|');
  }

  String _newKey() {
    final random = Random.secure().nextInt(1 << 32).toRadixString(16);
    return 'wd-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-$random';
  }

  Future<void> _openKyc() async {
    final kyc = widget.dashboard['kyc'] is Map ? mapOf(widget.dashboard['kyc']) : null;
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => KycScreen(kyc: kyc)),
    );
    if (result == true && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final signature = _signature();
    if (_idempotencyKey.isEmpty || signature != _keySignature) {
      _idempotencyKey = _newKey();
      _keySignature = signature;
    }
    final diamonds = int.tryParse(_diamonds.text.trim()) ?? 0;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await context.read<PulseApi>().submitWithdrawal(
            idempotencyKey: _idempotencyKey,
            method: _method,
            accountName: _accountName.text.trim(),
            accountNumber: _accountNumber.text.trim(),
            diamonds: diamonds,
            bankName: _bankName.text.trim(),
            note: _note.text.trim(),
          );
      if (!mounted) return;
      final request = mapOf(result['request']);
      final already = boolOf(result['alreadyProcessed']);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            already
                ? 'This withdrawal was already submitted (${stringOrNull(request['reference']) ?? 'pending'}).'
                : 'Withdrawal ${stringOrNull(request['reference']) ?? ''} submitted for review.',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = pulseErrorMessage(e, fallback: 'Could not submit your withdrawal request.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallet = mapOf(widget.dashboard['wallet']);
    final conversion = mapOf(widget.dashboard['conversion']);
    final rules = mapOf(widget.dashboard['rules']);
    final kyc = widget.dashboard['kyc'] is Map ? mapOf(widget.dashboard['kyc']) : null;
    final balance = intOf(wallet['balance']);
    final minimum = intOf(conversion['minWithdrawalDiamonds'], fallback: 1);
    final perUsd = intOf(conversion['diamondsPerUsd'], fallback: 1);
    final feeBps = intOf(conversion['withdrawalFeeBps']);
    final requireKyc = boolOf(rules['requireKyc'], fallback: true);
    final kycStatus = kyc == null ? 'NONE' : (stringOrNull(kyc['status']) ?? 'PENDING');
    final kycOk = !requireKyc || kycStatus == 'VERIFIED';
    final canWithdraw = boolOf(mapOf(widget.dashboard['eligibility'])['canWithdraw']);
    final methods = _methods();
    final selected = _selectedMethod();
    final diamonds = int.tryParse(_diamonds.text.trim()) ?? 0;
    final estimate = estimateWithdrawal(diamonds: diamonds, diamondsPerUsd: perUsd, feeBps: feeBps);
    final payoutNote = stringOrNull(rules['payoutNote']);
    final accountLabel = stringOrNull(selected['accountLabel']) ?? 'Account number';
    final bankLabel = stringOrNull(selected['bankLabel']) ?? 'Bank / network name';
    final needsBank = _method == 'bank_transfer';

    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Withdraw diamonds', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${formatDiamonds(balance)} diamonds available',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: _ink),
                ),
                const SizedBox(height: 4),
                Text(
                  'Minimum ${formatDiamonds(minimum)} diamonds \u2022 ${formatDiamonds(perUsd)} diamonds = \$1.00'
                  '${feeBps > 0 ? ' \u2022 fee ${(feeBps / 100).toStringAsFixed(2)}%' : ''}',
                  style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!canWithdraw)
            _Notice(
              message: boolOf(rules['withdrawalsEnabled'], fallback: true)
                  ? 'Withdrawals are available to women accounts only.'
                  : 'Withdrawals are currently paused by Pulse. Your diamonds stay in your balance.',
              isError: true,
            ),
          if (!kycOk) ...[
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF6E5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0x33B26A00)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.badge_outlined, color: Color(0xFFB26A00), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Identity verification: ${kycStatusLabel(kycStatus)}',
                          style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFB26A00), fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    kycStatus == 'PENDING'
                        ? 'Your identity is being reviewed. You can withdraw once an admin approves it.'
                        : kycStatus == 'REJECTED'
                            ? 'Your previous verification was rejected. Resubmit your ID to continue.'
                            : 'Verify your identity before requesting a withdrawal.',
                    style: const TextStyle(color: _ink, fontSize: 12.5, height: 1.4),
                  ),
                  if (kycStatus != 'PENDING') ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      key: const ValueKey('withdraw-verify-identity'),
                      onPressed: _openKyc,
                      icon: const Icon(Icons.verified_user_outlined, size: 18),
                      label: Text(kycStatus == 'REJECTED' ? 'Resubmit identity' : 'Verify identity'),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (!canWithdraw || !kycOk)
            const SizedBox.shrink()
          else
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) _Notice(message: _error!, isError: true),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Amount and payout method', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: _ink)),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const ValueKey('withdraw-diamonds'),
                          controller: _diamonds,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Diamonds to withdraw',
                            helperText: 'Between ${formatDiamonds(minimum)} and ${formatDiamonds(balance)}',
                            border: const OutlineInputBorder(),
                            suffixIcon: TextButton(
                              onPressed: () {
                                _diamonds.text = balance.toString();
                                setState(() {});
                              },
                              child: const Text('Max'),
                            ),
                          ),
                          validator: (value) {
                            final parsed = int.tryParse((value ?? '').trim());
                            if (parsed == null || parsed <= 0) return 'Enter how many diamonds to withdraw';
                            if (parsed < minimum) return 'Minimum withdrawal is ${formatDiamonds(minimum)} diamonds';
                            if (parsed > balance) return 'You only have ${formatDiamonds(balance)} diamonds available';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          key: const ValueKey('withdraw-method'),
                          initialValue: methods.any((m) => m['id'] == _method) ? _method : null,
                          decoration: const InputDecoration(
                            labelText: 'Payout method',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final method in methods)
                              DropdownMenuItem(
                                value: stringOrNull(method['id']) ?? '',
                                child: Text(stringOrNull(method['label']) ?? stringOrNull(method['id']) ?? 'Payout'),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) setState(() => _method = value);
                          },
                          validator: (value) => (value == null || value.isEmpty) ? 'Choose a payout method' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const ValueKey('withdraw-account-name'),
                          controller: _accountName,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Account holder name',
                            helperText: 'Must match your verified ID name',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final v = (value ?? '').trim();
                            if (v.length < 2) return 'Enter the account holder name';
                            if (v.length > 120) return 'Name is too long';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const ValueKey('withdraw-account-number'),
                          controller: _accountNumber,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: accountLabel,
                            border: const OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final v = (value ?? '').trim();
                            if (v.length < 3) return 'Enter $accountLabel';
                            if (v.length > 120) return 'Value is too long';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const ValueKey('withdraw-bank-name'),
                          controller: _bankName,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: needsBank ? 'Bank name' : '$bankLabel (optional)',
                            border: const OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (!needsBank) return null;
                            if ((value ?? '').trim().length < 2) return 'Bank name is required for bank transfers';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const ValueKey('withdraw-note'),
                          controller: _note,
                          maxLength: 240,
                          decoration: const InputDecoration(
                            labelText: 'Note for the reviewer (optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF6FD),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFBFE3F7)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Payout estimate', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF1577B5))),
                        const SizedBox(height: 8),
                        _PreviewRow(label: 'Requested', value: '${formatDiamonds(diamonds)} diamonds'),
                        if (estimate['feeDiamonds']! > 0)
                          _PreviewRow(label: 'Fee (${(feeBps / 100).toStringAsFixed(2)}%)', value: '-${formatDiamonds(estimate['feeDiamonds']!)} diamonds'),
                        _PreviewRow(label: 'Net diamonds', value: formatDiamonds(estimate['netDiamonds']!)),
                        _PreviewRow(
                          label: 'You receive',
                          value: formatUsdCents(estimate['payoutUsdCents']!),
                          emphasized: true,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'The server recalculates this amount and fixes the rate when your request is created. Payout is sent manually after review.',
                          style: TextStyle(color: _muted, fontSize: 11.5, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  if (payoutNote != null) ...[
                    const SizedBox(height: 8),
                    Text(payoutNote, style: const TextStyle(color: _muted, fontSize: 12, height: 1.4)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const ValueKey('withdraw-submit'),
                    onPressed: _submitting ? null : _submit,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: _submitting
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.lock_outline_rounded, size: 19),
                    label: Text(_submitting ? 'Submitting…' : 'Submit withdrawal request', style: const TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.label, required this.value, this.emphasized = false});

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(color: emphasized ? _ink : _muted, fontSize: emphasized ? 13.5 : 12.5, fontWeight: emphasized ? FontWeight.w900 : FontWeight.w500))),
          Text(value, style: TextStyle(color: emphasized ? const Color(0xFF1577B5) : _ink, fontSize: emphasized ? 15 : 12.5, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? const Color(0xFFD93025) : const Color(0xFFB26A00);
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
