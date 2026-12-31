import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/economy_helpers.dart';

const _pageBg = Color(0xFFF2F7FC);
const _cardBorder = Color(0xFFE2ECF6);
const _ink = Color(0xFF142133);
const _muted = Color(0xFF777C86);

/// Identity verification (KYC) for women who want to withdraw diamonds.
/// Shows the real review state returned by `/api/economy/kyc`.
class KycScreen extends StatefulWidget {
  const KycScreen({super.key, this.kyc});

  final Map<String, dynamic>? kyc;

  @override
  State<KycScreen> createState() => _KycScreenState();
}

class _KycScreenState extends State<KycScreen> {
  final _formKey = GlobalKey<FormState>();
  final _legalName = TextEditingController();
  final _country = TextEditingController();
  final _phone = TextEditingController();
  final _idNumber = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _status = 'NONE';
  String _idType = 'PASSPORT';
  String? _note;

  @override
  void initState() {
    super.initState();
    _apply(widget.kyc);
    _load();
  }

  void _apply(Map<String, dynamic>? kyc) {
    if (kyc == null) return;
    _status = (stringOrNull(kyc['status']) ?? 'NONE').toUpperCase();
    _note = stringOrNull(kyc['note']);
    final legalName = stringOrNull(kyc['legalName']);
    if (legalName != null) _legalName.text = legalName;
    final country = stringOrNull(kyc['country']);
    if (country != null && _country.text.isEmpty) _country.text = country;
    final phone = stringOrNull(kyc['phone']);
    if (phone != null) _phone.text = phone;
    final idType = stringOrNull(kyc['idType'])?.toUpperCase();
    if (idType != null && const ['PASSPORT', 'NATIONAL_ID', 'DRIVERS_LICENSE'].contains(idType)) {
      _idType = idType;
    }
    final idNumber = stringOrNull(kyc['idNumber']);
    if (idNumber != null && _idNumber.text.isEmpty) _idNumber.text = idNumber;
  }

  @override
  void dispose() {
    _legalName.dispose();
    _country.dispose();
    _phone.dispose();
    _idNumber.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<PulseApi>().getKyc();
      if (!mounted) return;
      final kyc = data['kyc'] is Map ? mapOf(data['kyc']) : null;
      setState(() {
        _apply(kyc);
        if (_country.text.isEmpty) {
          final userCountry = stringOrNull(context.read<PulseApi>().currentUser?['country']);
          if (userCountry != null) _country.text = userCountry;
        }
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load your verification status.');
      });
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().submitKyc(
            legalName: _legalName.text.trim(),
            idType: _idType,
            idNumber: _idNumber.text.trim(),
            country: _country.text.trim(),
            phone: _phone.text.trim(),
          );
      if (!mounted) return;
      final kyc = data['kyc'] is Map ? mapOf(data['kyc']) : null;
      setState(() {
        _saving = false;
        _apply(kyc);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Identity submitted for review.')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = pulseErrorMessage(e, fallback: 'Could not submit your identity.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final verified = _status == 'VERIFIED';
    final pending = _status == 'PENDING';
    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Identity verification', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  _statusCard(verified, pending),
                  const SizedBox(height: 12),
                  if (_error != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDECEA),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0x33D93025)),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Color(0xFFD93025), fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                    ),
                  if (verified)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.verified_user_rounded, color: Color(0xFF1F8A5B), size: 22),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Your identity is verified',
                                  style: TextStyle(fontWeight: FontWeight.w900, color: _ink, fontSize: 15),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Verified as ${_legalName.text.isEmpty ? 'your account name' : _legalName.text} (${kycIdTypeLabel(_idType)}). You can now request diamond withdrawals when you meet the minimum.',
                            style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4),
                          ),
                        ],
                      ),
                    )
                  else
                    Form(
                      key: _formKey,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              pending ? 'Update and resubmit' : 'Submit your identity',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: _ink),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Your details are only used to verify payouts and are reviewed by a Pulse admin. The ID number is masked after submission.',
                              style: TextStyle(color: _muted, fontSize: 12.5, height: 1.4),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              key: const ValueKey('kyc-legal-name'),
                              controller: _legalName,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Full legal name',
                                hintText: 'Exactly as shown on your ID',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final v = (value ?? '').trim();
                                if (v.length < 2) return 'Enter your full legal name';
                                if (v.length > 120) return 'Name is too long';
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              key: const ValueKey('kyc-id-type'),
                              initialValue: _idType,
                              decoration: const InputDecoration(
                                labelText: 'ID document type',
                                border: OutlineInputBorder(),
                              ),
                              items: const [
                                DropdownMenuItem(value: 'PASSPORT', child: Text('Passport')),
                                DropdownMenuItem(value: 'NATIONAL_ID', child: Text('National ID')),
                                DropdownMenuItem(value: 'DRIVERS_LICENSE', child: Text("Driver's licence")),
                              ],
                              onChanged: (value) {
                                if (value != null) setState(() => _idType = value);
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const ValueKey('kyc-id-number'),
                              controller: _idNumber,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'ID number',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final v = (value ?? '').trim();
                                if (v.length < 4) return 'Enter a valid ID number';
                                if (v.length > 60) return 'ID number is too long';
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const ValueKey('kyc-country'),
                              controller: _country,
                              textCapitalization: TextCapitalization.characters,
                              maxLength: 2,
                              decoration: const InputDecoration(
                                labelText: 'Country code (optional)',
                                hintText: 'NG',
                                border: OutlineInputBorder(),
                                counterText: '',
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const ValueKey('kyc-phone'),
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Phone number (optional)',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              key: const ValueKey('kyc-submit'),
                              onPressed: _saving ? null : _submit,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              child: _saving
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : Text(_status == 'PENDING' || _status == 'REJECTED' ? 'Resubmit for review' : 'Submit for review', style: const TextStyle(fontWeight: FontWeight.w900)),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _statusCard(bool verified, bool pending) {
    final color = kycStatusColor(_status);
    final bg = color.withValues(alpha: 0.09);
    String message;
    if (verified) {
      message = 'Your identity has been approved.';
    } else if (pending) {
      message = 'A Pulse admin is reviewing your submission. You will be able to withdraw as soon as it is approved.';
    } else if (_status == 'REJECTED') {
      message = 'Your previous submission was rejected. Check the note below, correct your details and resubmit.';
    } else {
      message = 'Verify your identity before requesting a diamond withdrawal.';
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            verified
                ? Icons.verified_user_rounded
                : pending
                    ? Icons.hourglass_top_rounded
                    : _status == 'REJECTED'
                        ? Icons.error_outline_rounded
                        : Icons.badge_outlined,
            color: color,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  kycStatusLabel(_status),
                  style: TextStyle(fontWeight: FontWeight.w900, color: color, fontSize: 14),
                ),
                const SizedBox(height: 3),
                Text(message, style: const TextStyle(color: _ink, fontSize: 12.5, height: 1.4)),
                if (_note != null) ...[
                  const SizedBox(height: 6),
                  Text('Reviewer note: $_note', style: const TextStyle(color: Color(0xFFD93025), fontSize: 12.5, fontWeight: FontWeight.w700)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
