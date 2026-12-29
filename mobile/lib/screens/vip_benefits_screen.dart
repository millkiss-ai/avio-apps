import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/vip_helpers.dart';
import '../utils/wallet_helpers.dart';
import '../widgets/vip_widgets.dart';
import '../widgets/wallet_widgets.dart';
import 'vip_membership_screen.dart';
import 'vip_subscription_screen.dart';

const _bg = Color(0xFFF6F7FB);
const _muted = Color(0xFF777C86);

/// Page 44 - VIP Benefits: VIP badge, profile visibility boost, advanced
/// discovery filters, additional profile customisation, exclusive gifts and
/// additional daily matching opportunities, each mapped to the plans that
/// include it and whether the current plan unlocks it.
class VipBenefitsScreen extends StatefulWidget {
  const VipBenefitsScreen({super.key});

  @override
  State<VipBenefitsScreen> createState() => _VipBenefitsScreenState();
}

class _VipBenefitsScreenState extends State<VipBenefitsScreen> {
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;
  String? _actionError;
  List<Map<String, dynamic>> _benefits = const [];
  List<Map<String, dynamic>> _plans = const [];
  Map<String, dynamic>? _currentPlan;
  Map<String, dynamic>? _subscription;
  Map<String, dynamic>? _pendingPayment;
  Map<String, dynamic>? _lastExpired;
  String _note = '';

  @override
  void initState() {
    super.initState();
    _load(initial: true);
  }

  Future<void> _load({bool initial = false, bool clearActionError = false}) async {
    if (!initial && !_loadedOnce && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final api = context.read<PulseApi>();
      final data = await api.getVipBenefits();
      if (!mounted) return;
      setState(() {
        _benefits = vipMapList(data['benefits']);
        _plans = vipMapList(data['plans']);
        _currentPlan = vipCurrentPlan(data);
        _subscription = vipSubscription(data);
        _pendingPayment = vipPendingPayment(data);
        _lastExpired = vipLastExpired(data);
        _note = (data['note'] as String?)?.trim() ?? '';
        _error = null;
        if (clearActionError) _actionError = null;
        _loading = false;
        _loadedOnce = true;
      });
    } catch (e) {
      if (!mounted) return;
      final message = pulseErrorMessage(e, fallback: 'Could not load VIP benefits.');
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

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  List<String> _availablePlanIds(Map<String, dynamic> benefit) {
    final ids = <String>[];
    for (final plan in vipMapList(benefit['availableIn'])) {
      final id = (plan['id'] as String?)?.trim() ?? '';
      if (id.isNotEmpty && !ids.contains(id)) ids.add(id);
    }
    if (ids.isEmpty) {
      final raw = benefit['availableInPlanIds'];
      if (raw is List) {
        for (final entry in raw) {
          final id = entry?.toString().trim() ?? '';
          if (id.isNotEmpty && !ids.contains(id)) ids.add(id);
        }
      }
    }
    return ids;
  }

  String _planLabelWithCount(Map<String, dynamic> plan) {
    final benefits = vipMapList(plan['benefits']);
    final keys = plan['benefitKeys'];
    final count = benefits.isNotEmpty ? benefits.length : (keys is List ? keys.length : 0);
    if (count == 0) return 'No VIP benefits';
    return '$count benefit${count == 1 ? '' : 's'}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('VIP Benefits', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            key: const ValueKey('vip-benefits-plans-icon'),
            tooltip: 'VIP membership plans',
            onPressed: () => _open(const VipMembershipScreen()),
            icon: const Icon(Icons.workspace_premium_outlined),
          ),
          IconButton(
            key: const ValueKey('vip-benefits-manage-icon'),
            tooltip: 'Manage subscription',
            onPressed: () => _open(const VipSubscriptionScreen()),
            icon: const Icon(Icons.manage_accounts_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : () => _load(clearActionError: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return WalletErrorState(message: _error!, onRetry: () => _load(initial: true));
    }
    final total = _benefits.length;
    final included = _benefits.where((benefit) => benefit['includedInCurrentPlan'] == true).length;
    final currentId = (_currentPlan?['id'] as String?)?.trim() ?? 'basic';
    final currentName = vipPlanName(_currentPlan);
    final isVip = _subscription?['isVip'] == true;
    final gradient = vipPlanGradient(currentId);
    final progress = total == 0 ? 0.0 : included / total;
    final lastExpired = _lastExpired;
    final pending = _pendingPayment;

    String subtitle;
    if (total == 0) {
      subtitle = 'The server did not return any VIP benefits yet.';
    } else if (included == total) {
      subtitle = 'All $total VIP benefits are included in your $currentName plan.';
    } else if (isVip) {
      subtitle =
          'Your $currentName plan includes $included of $total VIP benefits. Upgrade your membership to unlock the rest.';
    } else {
      subtitle =
          'You are on the free Basic plan. Upgrade to Silver, Gold or Premium to unlock VIP benefits.';
    }

    return RefreshIndicator(
      onRefresh: () => _load(clearActionError: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Container(
            key: const ValueKey('vip-benefits-hero'),
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradient,
              ),
              boxShadow: [
                BoxShadow(
                  color: gradient.last.withValues(alpha: 0.25),
                  blurRadius: 18,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 25),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MEMBER BENEFITS',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.1,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'VIP Benefits',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$currentName plan',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  total == 0 ? subtitle : '$included of $total benefits included',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20, height: 1.15),
                ),
                const SizedBox(height: 6),
                Text(subtitle, style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.4)),
                if (total > 0) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: Colors.white.withValues(alpha: 0.22),
                      valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('vip-benefits-view-plans'),
                        onPressed: () => _open(const VipMembershipScreen()),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: gradient.first,
                          minimumSize: const Size(0, 42),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                          textStyle: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                        icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                        label: const Text('View plans'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        key: const ValueKey('vip-benefits-manage'),
                        onPressed: () => _open(const VipSubscriptionScreen()),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
                          minimumSize: const Size(0, 42),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                          textStyle: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        child: const Text('Manage plan'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_actionError != null)
            WalletNotice(
              message: _actionError!,
              isError: true,
              onDismiss: () => setState(() => _actionError = null),
            ),
          if (lastExpired != null)
            WalletNotice(
              message:
                  'Your ${(lastExpired['planName'] as String?)?.trim() ?? 'VIP'} membership expired on ${formatWalletDate(lastExpired['expiredAt'])}. Renew a plan to unlock its benefits again.',
            ),
          if (pending != null)
            WalletNotice(
              message:
                  'You have a pending ${(pending['planName'] as String?)?.trim() ?? 'VIP'} checkout'
                  '${((pending['amountLabel'] as String?) ?? '').trim().isEmpty ? '' : ' (${pending['amountLabel']})'}. '
                  'Your benefits unlock only after Stripe payment is confirmed.',
              actionLabel: 'Open membership',
              onAction: () => _open(const VipMembershipScreen()),
            ),
          VipSectionHeader(
            title: 'Your VIP benefits',
            subtitle: total == 0
                ? null
                : 'Tap through the benefits below to see what each one does and which plans include it.',
          ),
          if (_benefits.isEmpty)
            const WalletEmptyState(
              icon: Icons.auto_awesome_outlined,
              title: 'No benefits returned',
              message: 'The server did not return any VIP benefits. Pull to refresh or try again later.',
            )
          else
            for (final benefit in _benefits)
              VipBenefitTile(
                benefit: benefit,
                included: benefit['includedInCurrentPlan'] == true,
                availablePlanIds: _availablePlanIds(benefit),
              ),
          if (_plans.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('Plans at a glance', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE6E8EF)),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < _plans.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: Color(0xFFE6E8EF)),
                    Builder(
                      builder: (context) {
                        final plan = _plans[i];
                        final planId = (plan['id'] as String?)?.trim() ?? 'basic';
                        final current = planId == currentId || plan['current'] == true;
                        final color = vipPlanColor(planId);
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.11),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(vipPlanIcon(planId), color: color, size: 20),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            vipPlanName(plan),
                                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                                          ),
                                        ),
                                        if (current) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEEF2FF),
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: const Text(
                                              'Current',
                                              style: TextStyle(
                                                color: Color(0xFF4F46E5),
                                                fontWeight: FontWeight.w800,
                                                fontSize: 10.5,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _planLabelWithCount(plan),
                                      style: const TextStyle(color: _muted, fontSize: 11.5),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    (plan['priceLabel'] as String?)?.trim() ?? '',
                                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: color),
                                  ),
                                  Text(
                                    vipPlanPriceCaption(plan),
                                    style: const TextStyle(color: _muted, fontSize: 10.5, fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('vip-benefits-upgrade'),
                onPressed: () => _open(const VipMembershipScreen()),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  textStyle: const TextStyle(fontWeight: FontWeight.w900),
                ),
                icon: const Icon(Icons.workspace_premium_rounded, size: 19),
                label: Text(included == total && total > 0 ? 'View membership plans' : 'Upgrade membership'),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, size: 15, color: _muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _note.isNotEmpty
                      ? _note
                      : 'VIP plans are billed monthly in USD through Stripe Checkout. Your membership and benefits activate only after the server verifies payment.',
                  style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.35),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
