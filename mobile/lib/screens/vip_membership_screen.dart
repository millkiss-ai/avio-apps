import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/vip_helpers.dart';
import '../utils/wallet_platform.dart';
import '../widgets/vip_widgets.dart';
import 'vip_benefits_screen.dart';
import 'vip_management_screen.dart';

const _bg = Color(0xFFF6F7FB);
const _muted = Color(0xFF777C86);

/// Page 43 — VIP Membership: displays Basic, Silver, Gold and Premium plans,
/// links to VIP Benefits (Page 44) and Subscription Management (Page 45), and
/// starts real Stripe Checkout flows on web (failing honestly when unconfigured).
class VipMembershipScreen extends StatefulWidget {
  const VipMembershipScreen({super.key});

  @override
  State<VipMembershipScreen> createState() => _VipMembershipScreenState();
}

class _VipMembershipScreenState extends State<VipMembershipScreen> {
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;
  String? _actionError;
  String? _busyPlanId;
  String _note = '';
  String? _currentPlanId;
  Map<String, dynamic>? _currentSubscription;
  Map<String, dynamic>? _pendingSubscription;
  List<Map<String, dynamic>> _plans = const [];
  List<Map<String, dynamic>> _methods = const [];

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
      final data = await context.read<PulseApi>().getVipPlans();
      if (!mounted) return;
      setState(() {
        _plans = vipAsMapList(data['plans']);
        _methods = vipAsMapList(data['methods']);
        _note = data['note'] as String? ?? '';
        _currentPlanId = data['currentPlanId'] as String?;
        _currentSubscription = vipAsMap(data['currentSubscription']);
        _pendingSubscription = vipAsMap(data['pendingSubscription']);
        _error = null;
        _actionError = null;
        _loading = false;
        _loadedOnce = true;
      });
    } catch (e) {
      if (!mounted) return;
      final message = pulseErrorMessage(e, fallback: 'Could not load VIP membership plans.');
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

  Future<void> _selectPlan(Map<String, dynamic> plan) async {
    final planId = (plan['id'] as String? ?? '').toUpperCase();
    final isUpgrade = plan['isUpgrade'] == true;
    if (planId.isEmpty || _busyPlanId != null) return;

    if (!kIsWeb) {
      setState(() {
        _actionError =
            'Native store subscriptions require Google Play Billing / App Store setup on this device. You can manage web checkout from a browser.';
      });
      return;
    }

    setState(() {
      _busyPlanId = planId;
      _actionError = null;
    });
    try {
      final api = context.read<PulseApi>();
      final result = isUpgrade
          ? await api.upgradeVip(planId: planId, provider: 'WEB_GATEWAY')
          : await api.subscribeVip(planId: planId, provider: 'WEB_GATEWAY');
      if (!mounted) return;
      final checkoutUrl = result['checkoutUrl'] as String? ?? '';
      if (checkoutUrl.isNotEmpty) {
        final opened = await openWalletCheckoutUrl(checkoutUrl);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              opened
                  ? 'Stripe Checkout opened. Membership activates after payment is confirmed.'
                  : 'Checkout created. Open the payment link from Manage Subscription.',
            ),
          ),
        );
      }
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionError = pulseErrorMessage(
          e,
          fallback: 'Could not start VIP checkout.',
        );
      });
    } finally {
      if (mounted) setState(() => _busyPlanId = null);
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
        title: const Text('VIP membership', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'VIP benefits',
            onPressed: () => _open(const VipBenefitsScreen()),
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
          IconButton(
            tooltip: 'Manage subscription',
            onPressed: () => _open(const VipManagementScreen()),
            icon: const Icon(Icons.manage_accounts_outlined),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return VipErrorState(message: _error!, onRetry: _load);

    final webMethod = vipWebMethod(_methods);
    final webConfigured = webMethod?['configured'] == true;
    final webReason = webMethod?['reason'] as String?;
    final webSetupHint = webMethod?['setupHint'] as String?;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          _buildHero(),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _open(const VipBenefitsScreen()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.auto_awesome_outlined, size: 19),
                  label: const Text('VIP benefits'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _open(const VipManagementScreen()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.settings_outlined, size: 19),
                  label: const Text('Manage plan'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_actionError != null)
            VipNoticeBanner(
              message: _actionError!,
              isError: true,
              onDismiss: () => setState(() => _actionError = null),
            ),
          if (!webConfigured)
            VipNoticeBanner(
              title: 'Web checkout not configured',
              message: [
                webReason ?? 'Stripe Checkout is not configured on this server yet.',
                if (webSetupHint != null && webSetupHint.isNotEmpty) webSetupHint,
              ].join(' '),
            ),
          if (_pendingSubscription != null) ...[
            VipNoticeBanner(
              title: 'Pending payment',
              message:
                  'Your ${_pendingSubscription!['planName'] ?? 'VIP'} checkout is awaiting confirmation. Open Manage plan to check status.',
            ),
          ],
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Subscription plans',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
            ),
          ),
          for (final plan in _plans)
            VipPlanCard(
              plan: plan,
              busy: _busyPlanId == (plan['id'] as String?)?.toUpperCase(),
              enabled: _busyPlanId == null,
              onSelect: () => _selectPlan(plan),
            ),
          if (_note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded, size: 15, color: _muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _note,
                    style: const TextStyle(color: _muted, fontSize: 11.8, height: 1.35),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHero() {
    final current = _currentSubscription;
    final hasActive = current != null && _currentPlanId != null;
    final gradient = hasActive
        ? vipPlanGradient(_currentPlanId)
        : const [Color(0xFF2B2358), Color(0xFF5448D8)];
    final expiresAt = vipFormatDate(current?['expiresAt']);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradient,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x2E2B2358), blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  hasActive ? vipPlanIcon(_currentPlanId) : Icons.workspace_premium_rounded,
                  color: const Color(0xFFFFD166),
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasActive ? '${current['planName'] ?? _currentPlanId} VIP' : 'Upgrade to VIP',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasActive
                          ? 'Active until $expiresAt'
                          : 'Choose Basic, Silver, Gold or Premium to unlock extra visibility and perks.',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.8, height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
