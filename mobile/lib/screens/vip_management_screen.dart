import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/vip_helpers.dart';
import '../utils/wallet_platform.dart';
import '../widgets/vip_widgets.dart';
import 'vip_benefits_screen.dart';
import 'vip_membership_screen.dart';

const _bg = Color(0xFFF6F7FB);
const _border = Color(0xFFE6E8EF);
const _muted = Color(0xFF777C86);

/// Page 45 — Subscription Management: displays current plan, subscription
/// expiry, renewal date, upgrade membership, cancel membership / resume
/// auto-renewal and payment history.
class VipManagementScreen extends StatefulWidget {
  const VipManagementScreen({super.key});

  @override
  State<VipManagementScreen> createState() => _VipManagementScreenState();
}

class _VipManagementScreenState extends State<VipManagementScreen> {
  bool _loading = true;
  bool _loadedOnce = false;
  bool _busyAction = false;
  bool _loadingMorePayments = false;
  String? _error;
  String? _actionError;

  Map<String, dynamic> _currentPlan = const {};
  Map<String, dynamic>? _subscription;
  dynamic _expiryDate;
  dynamic _renewalDate;
  bool _canUpgrade = false;
  bool _canCancel = false;
  bool _canResume = false;
  List<Map<String, dynamic>> _upgradeOptions = const [];
  List<Map<String, dynamic>> _payments = const [];
  int _paymentsTotal = 0;

  @override
  void initState() {
    super.initState();
    _load(initial: true);
  }

  Future<void> _load({bool initial = false}) async {
    if (!initial && !_loadedOnce && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<PulseApi>().getVipSubscription();
      if (!mounted) return;
      final payments = vipAsMapList(data['paymentHistory']);
      setState(() {
        _currentPlan = vipAsMap(data['currentPlan']) ?? const {};
        _subscription = vipAsMap(data['subscription']);
        _expiryDate = data['expiryDate'];
        _renewalDate = data['renewalDate'];
        _canUpgrade = data['canUpgrade'] == true;
        _canCancel = data['canCancel'] == true;
        _canResume = data['canResume'] == true;
        _upgradeOptions = vipAsMapList(data['upgradeOptions']);
        _payments = payments;
        _paymentsTotal = (data['paymentHistoryTotal'] as num?)?.toInt() ?? payments.length;
        _error = null;
        _actionError = null;
        _loading = false;
        _loadedOnce = true;
      });
    } catch (e) {
      if (!mounted) return;
      final message = pulseErrorMessage(e, fallback: 'Could not load subscription details.');
      setState(() {
        _loading = false;
        if (_loadedOnce) {
          _actionError = message;
        } else {
          _error = message;
        }
      });
    }
  }

  Future<void> _loadMorePayments() async {
    if (_loadingMorePayments || _payments.length >= _paymentsTotal) return;
    setState(() => _loadingMorePayments = true);
    try {
      final data = await context.read<PulseApi>().getVipPayments(
            take: 20,
            skip: _payments.length,
          );
      if (!mounted) return;
      final more = vipAsMapList(data['items']);
      setState(() {
        _payments = [..._payments, ...more];
        _paymentsTotal = (data['total'] as num?)?.toInt() ?? _payments.length;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionError = pulseErrorMessage(e, fallback: 'Could not load more payments.');
      });
    } finally {
      if (mounted) setState(() => _loadingMorePayments = false);
    }
  }

  Future<void> _upgradeTo(Map<String, dynamic> plan) async {
    final planId = (plan['id'] as String? ?? '').toUpperCase();
    if (planId.isEmpty || _busyAction) return;
    if (!kIsWeb) {
      setState(() {
        _actionError =
            'Native store upgrades require Google Play Billing / App Store setup on this device.';
      });
      return;
    }
    setState(() {
      _busyAction = true;
      _actionError = null;
    });
    try {
      final result = await context.read<PulseApi>().upgradeVip(
            planId: planId,
            provider: 'WEB_GATEWAY',
          );
      if (!mounted) return;
      final checkoutUrl = result['checkoutUrl'] as String? ?? '';
      if (checkoutUrl.isNotEmpty) {
        await openWalletCheckoutUrl(checkoutUrl);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Upgrade checkout started for ${plan['name'] ?? planId}. Benefits update after verified payment.',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionError = pulseErrorMessage(e, fallback: 'Could not start membership upgrade.');
      });
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _confirmCancel() async {
    final planName = _currentPlan['name'] as String? ?? 'VIP';
    final expires = vipFormatDate(_expiryDate, fallback: 'the end of your billing period');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel membership?'),
        content: Text(
          'Your $planName VIP benefits will stay active until $expires, and your membership will not renew automatically.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep membership'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD14343)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cancel membership'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busyAction = true;
      _actionError = null;
    });
    try {
      await context.read<PulseApi>().cancelVipSubscription();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Membership cancelled. Benefits remain active until expiry.'),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionError = pulseErrorMessage(e, fallback: 'Could not cancel membership.');
      });
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _resume() async {
    if (_busyAction) return;
    setState(() {
      _busyAction = true;
      _actionError = null;
    });
    try {
      await context.read<PulseApi>().resumeVipSubscription();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Auto-renewal resumed.')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionError = pulseErrorMessage(e, fallback: 'Could not resume auto-renewal.');
      });
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Manage subscription', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return VipErrorState(message: _error!, onRetry: _load);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          _buildSummaryCard(),
          const SizedBox(height: 12),
          if (_actionError != null)
            VipNoticeBanner(
              message: _actionError!,
              isError: true,
              onDismiss: () => setState(() => _actionError = null),
            ),
          if (_canUpgrade && _upgradeOptions.isNotEmpty) ...[
            const SizedBox(height: 4),
            const Text(
              'Upgrade membership',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            for (final option in _upgradeOptions) _buildUpgradeTile(option),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Payment history',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                ),
              ),
              if (_paymentsTotal > 0)
                Text(
                  '$_paymentsTotal total',
                  style: const TextStyle(color: _muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_payments.isEmpty)
            const VipEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No subscription payments yet',
              message: 'Your VIP subscriptions, upgrades, renewals and refunds will appear here.',
            )
          else ...[
            for (final payment in _payments) VipPaymentTile(payment: payment),
            if (_payments.length < _paymentsTotal)
              TextButton.icon(
                onPressed: _loadingMorePayments ? null : _loadMorePayments,
                icon: _loadingMorePayments
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.expand_more_rounded),
                label: const Text('Load more payments'),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    final planId = (_currentPlan['id'] as String? ?? 'FREE').toUpperCase();
    final planName = _currentPlan['name'] as String? ?? 'Free';
    final sub = _subscription;
    final status = sub?['status'] as String?;
    final cancelAtPeriodEnd = sub?['cancelAtPeriodEnd'] == true;
    final statusLabel = vipSubscriptionStatusLabel(status, cancelAtPeriodEnd: cancelAtPeriodEnd);
    final statusColor = vipSubscriptionStatusColor(status, cancelAtPeriodEnd: cancelAtPeriodEnd);
    final expiryText = vipFormatDate(_expiryDate, fallback: 'No active expiry');
    final renewalText = _renewalDate != null
        ? vipFormatDate(_renewalDate)
        : (cancelAtPeriodEnd ? 'Does not renew' : 'Not scheduled');
    final checkoutUrl = sub?['checkoutUrl'] as String?;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Current plan',
                      style: TextStyle(color: _muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          planId == 'FREE' ? 'Free plan' : '$planName VIP',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              color: statusColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(vipPlanIcon(planId), color: vipPlanColor(planId), size: 32),
            ],
          ),
          const Divider(height: 24, color: _border),
          _DetailRow(
            icon: Icons.event_busy_outlined,
            label: 'Subscription expiry',
            value: expiryText,
          ),
          const SizedBox(height: 10),
          _DetailRow(
            icon: Icons.autorenew_rounded,
            label: 'Renewal date',
            value: renewalText,
          ),
          if (checkoutUrl != null && checkoutUrl.isNotEmpty) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => openWalletCheckoutUrl(checkoutUrl),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Open pending Stripe Checkout'),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _open(const VipMembershipScreen()),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.workspace_premium_rounded, size: 19),
                  label: Text(planId == 'FREE' ? 'Choose plan' : 'Compare plans'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _open(const VipBenefitsScreen()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.auto_awesome_outlined, size: 19),
                  label: const Text('Benefits'),
                ),
              ),
            ],
          ),
          if (_canCancel) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busyAction ? null : _confirmCancel,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                foregroundColor: const Color(0xFFD14343),
                side: const BorderSide(color: Color(0xFFF0C9C9)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.cancel_outlined, size: 19),
              label: const Text('Cancel membership'),
            ),
          ],
          if (_canResume) ...[
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: _busyAction ? null : _resume,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.restore_rounded, size: 19),
              label: const Text('Resume auto-renewal'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUpgradeTile(Map<String, dynamic> option) {
    final id = (option['id'] as String? ?? 'BASIC').toUpperCase();
    final name = option['name'] as String? ?? id;
    final priceLabel = option['upgradePriceLabel'] as String? ?? option['priceLabel'] as String? ?? '';
    final prorated = option['prorated'] == true;
    final color = vipPlanColor(id);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(vipPlanIcon(id), color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Upgrade to $name',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
                Text(
                  prorated ? '$priceLabel today (prorated)' : '$priceLabel / 30 days',
                  style: const TextStyle(color: _muted, fontSize: 12.2),
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: _busyAction ? null : () => _upgradeTo(option),
            style: FilledButton.styleFrom(
              backgroundColor: color,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Upgrade'),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: const Color(0xFF6C63FF)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: _muted, fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}
