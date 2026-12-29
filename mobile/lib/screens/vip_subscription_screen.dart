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
import 'vip_membership_screen.dart';

const _bg = Color(0xFFF6F7FB);
const _border = Color(0xFFE6E8EF);
const _muted = Color(0xFF777C86);
const _danger = Color(0xFFD93025);

/// Page 45 - Subscription Management: current plan, subscription expiry,
/// renewal date, upgrade membership, cancel membership and payment history.
/// State and history come from the server; cancellation stops renewal at
/// period end and paid membership is only activated by verified payment.
class VipSubscriptionScreen extends StatefulWidget {
  const VipSubscriptionScreen({super.key});

  @override
  State<VipSubscriptionScreen> createState() => _VipSubscriptionScreenState();
}

class _VipSubscriptionScreenState extends State<VipSubscriptionScreen> {
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;
  String? _actionError;
  String? _actionSuccess;
  Map<String, dynamic>? _currentPlan;
  Map<String, dynamic>? _subscription;
  Map<String, dynamic>? _paymentMethod;
  Map<String, dynamic>? _pendingPayment;
  Map<String, dynamic>? _lastExpired;
  List<Map<String, dynamic>> _upgradeOptions = const [];
  List<Map<String, dynamic>> _paymentHistory = const [];
  int _historyTotal = 0;
  bool _canCancel = false;
  String _note = '';
  String? _busyPlanId;
  bool _cancelling = false;
  bool _checkingPayment = false;
  bool _openingCheckout = false;
  bool _loadingMore = false;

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
      final data = await api.getVipSubscription();
      if (!mounted) return;
      final history = vipMapList(data['paymentHistory']);
      setState(() {
        _currentPlan = vipCurrentPlan(data);
        _subscription = vipSubscription(data);
        _paymentMethod = vipPaymentMethod(data);
        _pendingPayment = vipPendingPayment(data);
        _lastExpired = vipLastExpired(data);
        _upgradeOptions = vipMapList(data['upgradeOptions']);
        _paymentHistory = history;
        _historyTotal = (data['paymentHistoryTotal'] as num?)?.toInt() ?? history.length;
        _canCancel = data['canCancel'] == true;
        _note = (data['note'] as String?)?.trim() ?? '';
        _error = null;
        if (clearActionError) _actionError = null;
        _loading = false;
        _loadedOnce = true;
      });
    } catch (e) {
      if (!mounted) return;
      final message = pulseErrorMessage(e, fallback: 'Could not load subscription management.');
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

  bool get _isCancelled =>
      _subscription?['cancelAtPeriodEnd'] == true ||
      (_subscription?['status'] as String?)?.trim().toUpperCase() == 'CANCELLED';

  Future<void> _loadMorePayments() async {
    if (_loadingMore) return;
    setState(() {
      _loadingMore = true;
      _actionError = null;
    });
    try {
      final api = context.read<PulseApi>();
      final data = await api.getVipPayments(take: 20, skip: _paymentHistory.length);
      if (!mounted) return;
      final items = vipMapList(data['items']);
      final existing = _paymentHistory.map((payment) => payment['id']).toSet();
      final merged = [
        ..._paymentHistory,
        ...items.where((payment) => !existing.contains(payment['id'])),
      ];
      setState(() {
        _paymentHistory = merged;
        _historyTotal = (data['total'] as num?)?.toInt() ?? merged.length;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _actionError = pulseErrorMessage(e, fallback: 'Could not load more payments.');
      });
    }
  }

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
              'Checkout is ready. Open the Stripe Checkout link in the pending card above to finish payment.';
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

  Future<void> _confirmCancel() async {
    if (_cancelling) return;
    final planName = vipPlanName(_currentPlan);
    final expires = vipExpiryLabel(_subscription);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel VIP membership?'),
        content: Text(
          'Your $planName benefits stay active until $expires. Your membership will not renew after that.',
        ),
        actions: [
          TextButton(
            key: const ValueKey('vip-keep-membership'),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep membership'),
          ),
          FilledButton(
            key: const ValueKey('vip-confirm-cancel'),
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: _danger, foregroundColor: Colors.white),
            child: const Text('Cancel membership'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _cancelMembership();
  }

  Future<void> _cancelMembership() async {
    setState(() {
      _cancelling = true;
      _actionError = null;
      _actionSuccess = null;
    });
    try {
      final api = context.read<PulseApi>();
      final data = await api.cancelVip();
      if (!mounted) return;
      final already = data['alreadyCancelled'] == true;
      final subscription = vipSubscription(data);
      final expires = vipExpiryLabel(subscription);
      setState(() {
        _cancelling = false;
        _actionSuccess = already
            ? 'Your membership is already cancelled. Benefits stay active until $expires.'
            : 'Membership cancelled. Your benefits stay active until $expires, and it will not renew.';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('VIP membership cancelled.')),
        );
      }
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cancelling = false;
        _actionError = pulseErrorMessage(e, fallback: 'Could not cancel your membership.');
      });
    }
  }

  String _headerSubtitle() {
    final planName = vipPlanName(_currentPlan);
    if (!_isVip) {
      return 'You are on the free Basic plan. Basic is free forever with no expiry or renewal — upgrade to Silver, Gold or Premium any time.';
    }
    final expires = vipExpiryLabel(_subscription);
    if (_isCancelled) {
      return 'Your $planName membership is cancelled and will not renew. Your VIP benefits stay active until $expires.';
    }
    final renewal = vipRenewalLabel(_subscription);
    return 'Your $planName membership is active and renews automatically on $renewal.';
  }

  String _headerBadge() {
    if (!_isVip) return 'Basic \u2022 Free';
    return _isCancelled ? 'Cancels at period end' : 'Active member';
  }

  String _renewalDetail() {
    if (!_isVip) return 'No renewal — Basic is free forever';
    if (_isCancelled) return 'No renewal — cancelled';
    final renewal = vipRenewalLabel(_subscription);
    return renewal.isEmpty ? 'No renewal scheduled' : renewal;
  }

  String _expiryDetail() {
    if (!_isVip) return 'No expiry — Basic is free forever';
    return vipExpiryLabel(_subscription);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Subscription Management', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            key: const ValueKey('vip-subscription-benefits-icon'),
            tooltip: 'VIP benefits',
            onPressed: () => _open(const VipBenefitsScreen()),
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
          IconButton(
            key: const ValueKey('vip-subscription-plans-icon'),
            tooltip: 'All VIP plans',
            onPressed: () => _open(const VipMembershipScreen()),
            icon: const Icon(Icons.workspace_premium_outlined),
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
    final status = _subscription?['status'] as String?;
    final statusColor = vipSubscriptionStatusColor(status, cancelAtPeriodEnd: _isCancelled);
    final paymentMethod = _paymentMethod;
    final notConfigured = paymentMethod != null && paymentMethod['configured'] != true;
    final lastExpired = _lastExpired;
    final daysRemaining = vipDaysRemainingLabel(_subscription);
    final startedAt = formatWalletDate(_subscription?['startedAt']);
    final pending = _pendingPayment;

    return RefreshIndicator(
      onRefresh: () => _load(clearActionError: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          VipHeaderCard(
            planId: currentId,
            planName: currentName,
            statusLabel: vipSubscriptionStatusLabel(status, cancelAtPeriodEnd: _isCancelled),
            statusColor: statusColor,
            badge: _headerBadge(),
            subtitle: _headerSubtitle(),
            primaryLabel: 'VIP benefits',
            primaryKey: const ValueKey('vip-subscription-benefits'),
            onPrimary: () => _open(const VipBenefitsScreen()),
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
                  'Your ${(lastExpired['planName'] as String?)?.trim() ?? 'VIP'} membership expired on ${formatWalletDate(lastExpired['expiredAt'])}. You are back on Basic; choose a plan to renew.',
            ),
          if (pending != null)
            VipPendingCheckoutCard(
              payment: pending,
              checking: _checkingPayment,
              opening: _openingCheckout,
              onCheck: _checkPending,
              onOpen: _openCheckoutUrl,
              onCopy: _copyCheckoutLink,
            ),

          // --- Current plan, expiry and renewal date ---
          const VipSectionHeader(title: 'Current membership'),
          Container(
            key: const ValueKey('vip-subscription-details'),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _border),
            ),
            child: Column(
              children: [
                VipDetailRow(
                  icon: vipPlanIcon(currentId),
                  label: 'Current plan',
                  value: '${vipPlanName(_currentPlan)} \u2022 ${vipPlanPriceCaption(_currentPlan ?? const {})}',
                  valueColor: vipPlanColor(currentId),
                ),
                const Divider(height: 1, color: _border),
                VipDetailRow(
                  icon: Icons.verified_user_outlined,
                  label: 'Subscription status',
                  value: _isVip
                      ? vipSubscriptionStatusLabel(status, cancelAtPeriodEnd: _isCancelled)
                      : 'Basic \u2022 Free forever',
                  valueColor: _isVip ? statusColor : _muted,
                ),
                const Divider(height: 1, color: _border),
                VipDetailRow(
                  icon: Icons.event_busy_outlined,
                  label: 'Subscription expiry',
                  value: _expiryDetail(),
                ),
                const Divider(height: 1, color: _border),
                VipDetailRow(
                  icon: Icons.autorenew_rounded,
                  label: 'Renewal date',
                  value: _renewalDetail(),
                  valueColor: _isVip && !_isCancelled ? const Color(0xFF1F8A5B) : null,
                ),
                if (_isVip && daysRemaining.isNotEmpty) ...[
                  const Divider(height: 1, color: _border),
                  VipDetailRow(
                    icon: Icons.hourglass_bottom_rounded,
                    label: 'Time remaining',
                    value: daysRemaining,
                  ),
                ],
                if (_isVip && startedAt.isNotEmpty) ...[
                  const Divider(height: 1, color: _border),
                  VipDetailRow(
                    icon: Icons.flag_outlined,
                    label: 'Member since',
                    value: startedAt,
                  ),
                ],
                if (_isVip) ...[
                  const Divider(height: 1, color: _border),
                  VipDetailRow(
                    icon: Icons.payment_rounded,
                    label: 'Billing',
                    value: 'Monthly \u2022 USD via Stripe Checkout',
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),

          // --- Upgrade membership ---
          VipSectionHeader(
            title: 'Upgrade membership',
            subtitle: _upgradeOptions.isEmpty
                ? null
                : _currentPlanId == 'basic'
                    ? 'You are on Basic. Subscribe to a VIP plan to unlock its benefits — billed monthly via Stripe Checkout.'
                    : 'Move to a higher plan. Downgrades are not supported; your $currentName benefits stay active until expiry.',
          ),
          if (_upgradeOptions.isEmpty)
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: vipPremiumColor.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.diamond_rounded, color: vipPremiumColor, size: 22),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      _currentPlanId == 'premium'
                          ? "You're on Premium — the highest VIP plan. It already includes every benefit."
                          : 'No higher VIP plans are available right now.',
                      style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final option in _upgradeOptions)
              VipPlanCard(
                plan: option,
                current: false,
                showBenefits: false,
                actionLabel: (option['action'] as String?) == 'subscribe'
                    ? 'Subscribe to ${vipPlanName(option)}'
                    : 'Upgrade to ${vipPlanName(option)}',
                actionEnabled: _busyPlanId == null,
                busy: _busyPlanId == (option['id'] as String?)?.trim(),
                actionKey: ValueKey('vip-upgrade-action-${option['id']}'),
                onAction: () => _startPlan(option),
              ),
          const SizedBox(height: 4),

          // --- Cancel membership ---
          const VipSectionHeader(title: 'Cancel membership'),
          Container(
            key: const ValueKey('vip-cancel-section'),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  !_isVip
                      ? 'You are on the free Basic plan. There is no paid membership to cancel — Basic has no expiry and no renewal.'
                      : _isCancelled
                          ? 'Your $currentName membership is cancelled and will not renew. Your VIP benefits stay active until ${vipExpiryLabel(_subscription)}.'
                          : 'Cancelling stops future renewals. You keep your $currentName benefits until ${vipExpiryLabel(_subscription)}, and you can subscribe again later.',
                  style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const ValueKey('vip-cancel-button'),
                    onPressed: (_isVip && !_isCancelled && _canCancel && !_cancelling) ? _confirmCancel : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _danger,
                      side: BorderSide(
                        color: (_isVip && !_isCancelled && _canCancel) ? _danger.withValues(alpha: 0.6) : _border,
                      ),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      textStyle: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    icon: _cancelling
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(_isCancelled ? Icons.event_busy_rounded : Icons.cancel_outlined, size: 19),
                    label: Text(
                      _cancelling
                          ? 'Cancelling...'
                          : !_isVip
                              ? 'Cancel membership (Basic is free)'
                              : _isCancelled
                                  ? 'Cancellation scheduled'
                                  : 'Cancel membership',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // --- Payment history ---
          VipSectionHeader(
            title: 'Payment history',
            subtitle: _historyTotal > 0
                ? '$_historyTotal payment${_historyTotal == 1 ? '' : 's'} \u2022 pending and failed attempts are shown honestly.'
                : 'Subscription payments, upgrades and renewals appear here after payment is confirmed.',
          ),
          if (_paymentHistory.isEmpty)
            const WalletEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No VIP payments yet',
              message:
                  'When you subscribe to Silver, Gold or Premium, every payment attempt and confirmed charge will be listed here with its status and reference.',
            )
          else ...[
            for (final payment in _paymentHistory) VipPaymentTile(payment: payment),
            if (_paymentHistory.length < _historyTotal) ...[
              const SizedBox(height: 2),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  key: const ValueKey('vip-load-more-payments'),
                  onPressed: _loadingMore ? null : _loadMorePayments,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    textStyle: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  child: _loadingMore
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text('Load more payments (${_paymentHistory.length} of $_historyTotal)'),
                ),
              ),
            ],
          ],
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, size: 15, color: _muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _note.isNotEmpty
                      ? _note
                      : 'VIP plans are billed monthly in USD through Stripe Checkout. Your membership and benefits are activated only after the server verifies payment; Basic is free forever.',
                  style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.35),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.shield_outlined, size: 15, color: _muted),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Payments are processed securely by Stripe. Pulse never stores your card details, and expired or cancelled memberships automatically return to the free Basic plan.',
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
