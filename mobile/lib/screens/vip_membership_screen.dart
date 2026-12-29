import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/vip_helpers.dart';
import '../utils/wallet_helpers.dart';
import '../utils/wallet_platform.dart';
import '../widgets/vip_widgets.dart';
import '../widgets/wallet_widgets.dart';
import 'payment_methods_screen.dart';
import 'vip_benefits_screen.dart';
import 'vip_subscription_screen.dart';

const _bg = Color(0xFFF2F7FC);
const _muted = Color(0xFF777C86);
const _gold = Color(0xFFB77900);

/// Page 43 - VIP Membership: Basic, Silver, Gold and Premium plans from the
/// server with the current plan highlighted. Paid plans start a real Stripe
/// Checkout subscription and activate only after the signed webhook confirms
/// payment; unconfigured Stripe fails honestly with the server's setup hint.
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
  String? _actionSuccess;
  List<Map<String, dynamic>> _plans = const [];
  Map<String, dynamic>? _currentPlan;
  Map<String, dynamic>? _subscription;
  Map<String, dynamic>? _paymentMethod;
  Map<String, dynamic>? _pendingPayment;
  Map<String, dynamic>? _lastExpired;
  String _note = '';
  String? _busyPlanId;
  bool _checkingPayment = false;
  bool _openingCheckout = false;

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
      final data = await api.getVipPlans();
      if (!mounted) return;
      final plans = vipMapList(data['plans']);
      plans.sort(
        (a, b) => ((a['rank'] as num?)?.toInt() ?? 0).compareTo((b['rank'] as num?)?.toInt() ?? 0),
      );
      setState(() {
        _plans = plans;
        _currentPlan = vipCurrentPlan(data);
        _subscription = vipSubscription(data);
        _paymentMethod = vipPaymentMethod(data);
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

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  String get _currentPlanId => (_currentPlan?['id'] as String?)?.trim() ?? 'basic';

  bool get _isVip => _subscription?['isVip'] == true;

  Future<void> _startPlan(Map<String, dynamic> plan) async {
    final planId = (plan['id'] as String?)?.trim() ?? '';
    if (planId.isEmpty || _busyPlanId != null) return;
    final useUpgrade = _currentPlanId != 'basic';
    setState(() {
      _busyPlanId = planId;
      _actionError = null;
      _actionSuccess = null;
    });
    try {
      final api = context.read<PulseApi>();
      final data = useUpgrade ? await api.upgradeVip(planId) : await api.subscribeVip(planId);
      if (!mounted) return;
      final payment = vipMap(data['payment']);
      final url = (data['checkoutUrl'] as String?)?.trim() ??
          (payment?['checkoutUrl'] as String?)?.trim() ??
          '';
      setState(() {
        _busyPlanId = null;
        if (payment != null) {
          _pendingPayment = {...payment, 'checkoutUrl': url};
        }
        if (payment == null || url.isEmpty) {
          _actionError =
              'The server created the VIP payment but did not return a Stripe Checkout link. Check your payment history or try again.';
        }
      });
      if (url.isEmpty) return;
      final opened = await openWalletCheckoutUrl(url);
      if (!mounted) return;
      if (!opened) {
        setState(() {
          _actionSuccess =
              'Checkout is ready. Open the Stripe Checkout link in the pending card below to finish payment.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyPlanId = null;
        _actionError = pulseErrorMessage(e, fallback: 'Could not start VIP checkout.');
      });
    }
  }

  Future<void> _openCheckoutUrl() async {
    final url = vipPendingCheckoutUrl(_pendingPayment);
    if (url.isEmpty || _openingCheckout) return;
    setState(() => _openingCheckout = true);
    final opened = await openWalletCheckoutUrl(url);
    if (!mounted) return;
    setState(() => _openingCheckout = false);
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open a browser tab. Copy the checkout link and open it in your browser.'),
        ),
      );
    }
  }

  Future<void> _copyCheckoutLink() async {
    final url = vipPendingCheckoutUrl(_pendingPayment);
    if (url.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Checkout link copied.')),
    );
  }

  Future<void> _checkPending({bool quietIfPending = false}) async {
    final pending = _pendingPayment;
    if (pending == null || _checkingPayment) return;
    final id = (pending['id'] as String?)?.trim() ?? '';
    final reference = (pending['reference'] as String?)?.trim() ?? '';
    final idOrReference = id.isNotEmpty ? id : reference;
    if (idOrReference.isEmpty) return;
    setState(() {
      _checkingPayment = true;
      _actionError = null;
    });
    try {
      final api = context.read<PulseApi>();
      final data = await api.getVipPayment(idOrReference);
      if (!mounted) return;
      final payment = vipMap(data['payment']);
      final status = (payment?['status'] as String?)?.trim().toUpperCase() ?? '';
      final reason = (payment?['failureReason'] as String?)?.trim() ?? '';
      final planName = (payment?['planName'] as String?)?.trim() ?? vipPlanName(payment);
      final subscription = vipSubscription(data);
      if (status == 'PAID') {
        final renewal = formatWalletDate(subscription?['renewalDate']);
        setState(() {
          _checkingPayment = false;
          _pendingPayment = null;
          _actionSuccess = renewal.isEmpty
              ? '$planName membership is active.'
              : '$planName membership is active. Renews on $renewal.';
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Payment confirmed. Welcome to VIP $planName.')),
          );
        }
        await _load();
        return;
      }
      if (status == 'PENDING') {
        setState(() {
          _checkingPayment = false;
          _pendingPayment = {...pending, ...?payment};
        });
        if (!quietIfPending && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Payment is still pending. Finish paying in Stripe Checkout, then check again.'),
            ),
          );
        }
        return;
      }
      setState(() {
        _checkingPayment = false;
        _pendingPayment = null;
        _actionError = status == 'FAILED'
            ? 'Payment failed${reason.isEmpty ? '.' : ': $reason'}'
            : 'Checkout was ${status == 'CANCELLED' ? 'cancelled' : 'not completed'}${reason.isEmpty ? '.' : ': $reason'}';
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checkingPayment = false;
        _actionError = pulseErrorMessage(e, fallback: 'Could not check the payment status.');
      });
    }
  }

  String _planActionLabel(Map<String, dynamic> plan) {
    final planId = (plan['id'] as String?)?.trim() ?? 'basic';
    if (planId == _currentPlanId) return 'Current plan';
    if (vipPlanIsBasic(plan)) return 'Default plan';
    if (_currentPlanId == 'basic') return 'Subscribe';
    if (vipPlanRank(planId) > vipPlanRank(_currentPlanId)) return 'Upgrade';
    return 'Downgrade unavailable';
  }

  bool _planActionEnabled(Map<String, dynamic> plan) {
    final planId = (plan['id'] as String?)?.trim() ?? 'basic';
    if (planId == _currentPlanId) return false;
    if (vipPlanIsBasic(plan)) return false;
    if (_currentPlanId == 'basic') return true;
    return vipPlanRank(planId) > vipPlanRank(_currentPlanId);
  }

  String _headerSubtitle() {
    final planName = vipPlanName(_currentPlan);
    if (!_isVip) {
      return 'You are on the free Basic plan. Basic is free forever with no expiry or renewal — choose Silver, Gold or Premium to unlock VIP benefits.';
    }
    final subscription = _subscription;
    final cancelled = subscription?['cancelAtPeriodEnd'] == true ||
        (subscription?['status'] as String?)?.trim().toUpperCase() == 'CANCELLED';
    final expires = vipExpiryLabel(subscription);
    if (cancelled) {
      return 'Your $planName membership is cancelled and will not renew. You keep your VIP benefits until $expires.';
    }
    final renewal = vipRenewalLabel(subscription);
    return 'Your $planName membership is active. It renews automatically on $renewal.';
  }

  String _headerBadge() {
    if (!_isVip) return 'Basic \u2022 Free';
    final subscription = _subscription;
    final cancelled = subscription?['cancelAtPeriodEnd'] == true ||
        (subscription?['status'] as String?)?.trim().toUpperCase() == 'CANCELLED';
    return cancelled ? 'Cancels at period end' : 'Active member';
  }

  List<MapEntry<String, String>> _headerRows() {
    final rows = <MapEntry<String, String>>[];
    final current = _currentPlan;
    rows.add(MapEntry('Current plan', '${vipPlanName(current)} \u2022 ${vipPlanPriceCaption(current ?? const {})}'));
    if (_isVip) {
      rows.add(MapEntry('Expires', vipExpiryLabel(_subscription)));
      rows.add(MapEntry(
        'Renewal',
        vipRenewalLabel(_subscription),
      ));
    } else {
      rows.add(const MapEntry('Expiry', 'No expiry'));
      rows.add(const MapEntry('Renewal', 'No renewal'));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('VIP Membership', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            key: const ValueKey('vip-open-benefits'),
            tooltip: 'VIP benefits',
            onPressed: () => _open(const VipBenefitsScreen()),
            icon: const Icon(Icons.workspace_premium_outlined),
          ),
          IconButton(
            key: const ValueKey('vip-open-subscription'),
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
    final currentId = _currentPlanId;
    final currentName = vipPlanName(_currentPlan);
    final subscriptionStatus = _subscription?['status'] as String?;
    final cancelled = _subscription?['cancelAtPeriodEnd'] == true || subscriptionStatus == 'CANCELLED';
    final paymentMethod = _paymentMethod;
    final notConfigured = paymentMethod != null && paymentMethod['configured'] != true;
    final lastExpired = _lastExpired;

    return RefreshIndicator(
      onRefresh: () => _load(clearActionError: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          VipHeaderCard(
            planId: currentId,
            planName: currentName,
            statusLabel: vipSubscriptionStatusLabel(subscriptionStatus, cancelAtPeriodEnd: cancelled),
            statusColor: vipSubscriptionStatusColor(subscriptionStatus, cancelAtPeriodEnd: cancelled),
            badge: _headerBadge(),
            subtitle: _headerSubtitle(),
            rows: _headerRows(),
            secondaryLabel: 'VIP benefits',
            secondaryKey: const ValueKey('vip-header-benefits'),
            onSecondary: () => _open(const VipBenefitsScreen()),
            primaryLabel: 'Manage subscription',
            primaryKey: const ValueKey('vip-header-manage'),
            onPrimary: () => _open(const VipSubscriptionScreen()),
          ),
          const SizedBox(height: 14),
          if (_actionSuccess != null)
            WalletNotice(
              message: _actionSuccess!,
              isSuccess: true,
              onDismiss: () => setState(() => _actionSuccess = null),
            ),
          if (_actionError != null)
            WalletNotice(
              message: _actionError!,
              isError: true,
              onDismiss: () => setState(() => _actionError = null),
            ),
          if (notConfigured) ...[
            WalletNotice(
              message: [
                (paymentMethod['reason'] as String?)?.trim() ?? 'Paid VIP checkout is not configured on this server.',
                if (((paymentMethod['setupHint'] as String?) ?? '').trim().isNotEmpty)
                  (paymentMethod['setupHint'] as String).trim(),
              ].join('\n'),
              actionLabel: 'Payment methods',
              onAction: () => _open(const PaymentMethodsScreen()),
            ),
          ],
          if (lastExpired != null)
            WalletNotice(
              message:
                  'Your ${(lastExpired['planName'] as String?)?.trim() ?? 'VIP'} membership expired on ${formatWalletDate(lastExpired['expiredAt'])}. Choose a plan to renew your benefits.',
            ),
          if (_pendingPayment != null)
            VipPendingCheckoutCard(
              payment: _pendingPayment!,
              checking: _checkingPayment,
              opening: _openingCheckout,
              onCheck: _checkPending,
              onOpen: _openCheckoutUrl,
              onCopy: _copyCheckoutLink,
            ),
          VipSectionHeader(
            title: 'Choose your plan',
            subtitle:
                'Paid plans renew monthly in USD through Stripe Checkout. Your plan and benefits activate only after the server verifies payment.',
            trailing: TextButton(
              onPressed: () => _open(const VipBenefitsScreen()),
              child: const Text('Compare benefits', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
          for (final plan in _plans)
            VipPlanCard(
              plan: plan,
              current: (plan['id'] as String?)?.trim() == currentId,
              actionLabel: _planActionLabel(plan),
              actionEnabled: _planActionEnabled(plan),
              busy: _busyPlanId == (plan['id'] as String?)?.trim(),
              actionKey: ValueKey('vip-plan-action-${plan['id']}'),
              onAction: () => _startPlan(plan),
            ),
          if (_plans.isEmpty)
            const WalletEmptyState(
              icon: Icons.workspace_premium_outlined,
              title: 'No plans returned',
              message: 'The server did not return any VIP plans. Pull to refresh or try again later.',
            ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, size: 15, color: _muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _note.isNotEmpty
                      ? _note
                      : 'VIP membership is billed monthly. Basic is free forever; paid plans require real payment confirmation.',
                  style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.35),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lock_outline_rounded, size: 15, color: _gold),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Honest status: membership state, expiry, renewal and payment history come from the Pulse server. Paying for VIP never hides failed or pending payments.',
                  style: TextStyle(color: _muted, fontSize: 11.5, height: 1.35),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
