import 'package:flutter/material.dart';

import '../utils/vip_helpers.dart';
import 'wallet_widgets.dart';

const _muted = Color(0xFF777C86);
const _border = Color(0xFFE6E8EF);
const _primary = Color(0xFF6C63FF);
const _success = Color(0xFF1F8A5B);
const _danger = Color(0xFFD93025);

/// Compact VIP tier badge used on profiles, rankings and leaderboards.
/// Accepts either a public lowercase plan id or the uppercase internal tier
/// id returned by profile/ranking payloads.
class VipBadgePill extends StatelessWidget {
  const VipBadgePill({
    super.key,
    this.planId,
    this.label,
    this.compact = false,
  });

  final String? planId;
  final String? label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = vipPlanGradient(planId);
    final id = (planId ?? '').trim().toLowerCase();
    final resolvedId = id == 'silver' || id == 'gold' || id == 'premium' ? id : 'basic';
    final fallback = resolvedId == 'basic'
        ? 'VIP'
        : '${vipPlanTitle(resolvedId)} VIP';
    final text = (label ?? '').trim().isNotEmpty ? label!.trim() : fallback;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 10,
        vertical: compact ? 2.5 : 5,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(colors: colors),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            vipPlanIcon(resolvedId),
            size: compact ? 11 : 13,
            color: Colors.white,
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 9.5 : 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Gradient hero card used on Pages 43 and 45. Reflects the current plan and
/// subscription state returned by the API (never a hard-coded "VIP" state).
class VipHeaderCard extends StatelessWidget {
  const VipHeaderCard({
    super.key,
    required this.planId,
    required this.planName,
    required this.statusLabel,
    required this.statusColor,
    required this.subtitle,
    this.badge,
    this.rows = const [],
    this.primaryLabel,
    this.onPrimary,
    this.primaryKey,
    this.secondaryLabel,
    this.onSecondary,
    this.secondaryKey,
  });

  final String planId;
  final String planName;
  final String statusLabel;
  final Color statusColor;
  final String subtitle;
  final String? badge;
  final List<MapEntry<String, String>> rows;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final Key? primaryKey;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final Key? secondaryKey;

  @override
  Widget build(BuildContext context) {
    final gradient = vipPlanGradient(planId);
    return Container(
      key: const ValueKey('vip-header-card'),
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
            color: gradient.last.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 10),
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
                child: Icon(vipPlanIcon(planId), color: Colors.white, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'VIP MEMBERSHIP',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$planName plan',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 27,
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
                  badge ?? statusLabel,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            subtitle,
            style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
          ),
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            rows[i].key,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            rows[i].value,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (secondaryLabel != null || primaryLabel != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                if (secondaryLabel != null && onSecondary != null) ...[
                  Expanded(
                    child: OutlinedButton(
                      key: secondaryKey,
                      onPressed: onSecondary,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
                        minimumSize: const Size(0, 42),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        textStyle: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      child: Text(secondaryLabel!),
                    ),
                  ),
                  if (primaryLabel != null && onPrimary != null) const SizedBox(width: 10),
                ],
                if (primaryLabel != null && onPrimary != null)
                  Expanded(
                    child: FilledButton(
                      key: primaryKey,
                      onPressed: onPrimary,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: gradient.first,
                        minimumSize: const Size(0, 42),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        textStyle: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                      child: Text(primaryLabel!),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Plan card for Basic, Silver, Gold and Premium (Pages 43 and 45).
class VipPlanCard extends StatelessWidget {
  const VipPlanCard({
    super.key,
    required this.plan,
    required this.current,
    required this.actionLabel,
    required this.actionEnabled,
    required this.busy,
    this.onAction,
    this.onBenefits,
    this.showBenefits = true,
    this.actionKey,
  });

  final Map<String, dynamic> plan;
  final bool current;
  final String actionLabel;
  final bool actionEnabled;
  final bool busy;
  final VoidCallback? onAction;
  final VoidCallback? onBenefits;
  final bool showBenefits;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final planId = (plan['id'] as String?)?.trim() ?? 'basic';
    final name = vipPlanName(plan);
    final tagline = (plan['tagline'] as String?)?.trim() ?? '';
    final description = (plan['description'] as String?)?.trim() ?? '';
    final priceLabel = (plan['priceLabel'] as String?)?.trim() ?? '';
    final isBasic = vipPlanIsBasic(plan);
    final intervalLabel = (plan['intervalLabel'] as String?)?.trim() ?? '';
    final priceCaption = isBasic
        ? vipPlanPriceCaption(plan)
        : 'per ${intervalLabel.isEmpty ? 'month' : intervalLabel}';
    final popular = plan['popular'] == true;
    final color = vipPlanColor(planId);
    final accent = vipPlanAccent(planId);
    final benefits = vipMapList(plan['benefits']);
    final benefitTitles = benefits.isNotEmpty
        ? benefits.map((benefit) => (benefit['title'] as String?)?.trim() ?? '').where((t) => t.isNotEmpty).toList()
        : (plan['benefitKeys'] is List
            ? (plan['benefitKeys'] as List).map((key) => vipPlanBenefitTitle(key.toString())).toList()
            : const <String>[]);

    return Container(
      key: ValueKey('vip-plan-$planId'),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: current ? _primary : (popular ? accent.withValues(alpha: 0.75) : _border),
          width: current || popular ? 1.6 : 1,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x0F1B2140), blurRadius: 14, offset: Offset(0, 6)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (popular || current)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: current ? const [Color(0xFF4F46E5), Color(0xFF6C63FF)] : [accent, color],
                  ),
                ),
                child: Text(
                  current ? 'YOUR CURRENT PLAN' : 'MOST POPULAR',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 10.5,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(vipPlanIcon(planId), color: color, size: 25),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, height: 1.1),
                            ),
                            if (tagline.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                tagline,
                                style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.3),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            priceLabel,
                            style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: color, height: 1.1),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            priceCaption,
                            style: const TextStyle(color: _muted, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      description,
                      style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4),
                    ),
                  ],
                  if (showBenefits) ...[
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: _border),
                    const SizedBox(height: 10),
                    if (benefitTitles.isEmpty)
                      const Text(
                        'No VIP benefits included — standard Pulse access only.',
                        style: TextStyle(color: _muted, fontSize: 12.5, height: 1.35),
                      )
                    else
                      for (final title in benefitTitles) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.check_circle_rounded, size: 17, color: color),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  title,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.3),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                  ],
                  if (onBenefits != null) ...[
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: onBenefits,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(0, 34),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.info_outline_rounded, size: 16),
                        label: const Text('See all VIP benefits', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: current
                        ? OutlinedButton.icon(
                            key: actionKey,
                            onPressed: null,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                            ),
                            icon: const Icon(Icons.check_circle_outline_rounded, size: 19),
                            label: Text(actionLabel, style: const TextStyle(fontWeight: FontWeight.w900)),
                          )
                        : FilledButton(
                            key: actionKey,
                            onPressed: actionEnabled && !busy ? onAction : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: isBasic ? const Color(0xFF475569) : color,
                              foregroundColor: Colors.white,
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                              textStyle: const TextStyle(fontWeight: FontWeight.w900),
                            ),
                            child: busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : Text(actionLabel),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Benefit tile for Page 44 (and benefit previews) with plan availability.
class VipBenefitTile extends StatelessWidget {
  const VipBenefitTile({
    super.key,
    required this.benefit,
    required this.included,
    this.availablePlanIds = const [],
  });

  final Map<String, dynamic> benefit;
  final bool included;
  final List<String> availablePlanIds;

  @override
  Widget build(BuildContext context) {
    final key = (benefit['key'] as String?)?.trim() ?? '';
    final title = (benefit['title'] as String?)?.trim() ?? 'VIP benefit';
    final description = (benefit['description'] as String?)?.trim() ?? '';
    final accent = vipBenefitAccent(availablePlanIds);
    return Container(
      key: ValueKey('vip-benefit-$key'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: included ? accent.withValues(alpha: 0.55) : _border, width: included ? 1.5 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(vipBenefitIcon(key), color: accent, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, height: 1.2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: (included ? _success : _muted).withValues(alpha: 0.11),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            included ? 'Included' : 'Locked',
                            style: TextStyle(
                              color: included ? _success : _muted,
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(description, style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (availablePlanIds.isNotEmpty) ...[
            const SizedBox(height: 11),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Available in:',
                  style: TextStyle(color: _muted, fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
                for (final planId in availablePlanIds)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: vipPlanColor(planId).withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      vipPlanTitle(planId),
                      style: TextStyle(
                        color: vipPlanColor(planId),
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Pending Stripe Checkout card: never claims VIP before the webhook confirms.
class VipPendingCheckoutCard extends StatelessWidget {
  const VipPendingCheckoutCard({
    super.key,
    required this.payment,
    required this.checking,
    required this.opening,
    required this.onCheck,
    required this.onOpen,
    required this.onCopy,
  });

  final Map<String, dynamic> payment;
  final bool checking;
  final bool opening;
  final VoidCallback onCheck;
  final VoidCallback onOpen;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final planName = (payment['planName'] as String?)?.trim() ?? 'VIP';
    final amountLabel = (payment['amountLabel'] as String?)?.trim() ?? '';
    final reference = (payment['reference'] as String?)?.trim() ?? '';
    final url = vipPendingCheckoutUrl(payment);
    return Container(
      key: const ValueKey('vip-pending-checkout'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF2D49B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.hourglass_top_rounded, color: Color(0xFFB26A00), size: 21),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Checkout pending — $planName${amountLabel.isEmpty ? '' : ' \u2022 $amountLabel'}',
                      style: const TextStyle(
                        color: Color(0xFF8A5300),
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Your plan is not active yet. Finish paying in Stripe Checkout; VIP activates only after the server verifies payment.',
                      style: TextStyle(color: Color(0xFF8A5300), fontSize: 12, height: 1.35),
                    ),
                    if (reference.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        'Reference: $reference',
                        style: const TextStyle(color: Color(0xFF8A5300), fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (url.isNotEmpty)
                FilledButton.icon(
                  key: const ValueKey('vip-open-checkout'),
                  onPressed: opening ? null : onOpen,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB26A00),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 38),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  icon: opening
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.open_in_new_rounded, size: 17),
                  label: const Text('Open checkout', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              OutlinedButton.icon(
                key: const ValueKey('vip-check-payment'),
                onPressed: checking ? null : onCheck,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF8A5300),
                  side: const BorderSide(color: Color(0xFFD9A441)),
                  minimumSize: const Size(0, 38),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
                icon: checking
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF8A5300)),
                      )
                    : const Icon(Icons.refresh_rounded, size: 17),
                label: const Text("I've paid — check status", style: TextStyle(fontWeight: FontWeight.w800)),
              ),
              if (url.isNotEmpty)
                TextButton.icon(
                  key: const ValueKey('vip-copy-checkout'),
                  onPressed: onCopy,
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFF8A5300)),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy link', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Payment history row for Page 43/45 history lists.
class VipPaymentTile extends StatelessWidget {
  const VipPaymentTile({super.key, required this.payment});

  final Map<String, dynamic> payment;

  @override
  Widget build(BuildContext context) {
    final id = (payment['id'] as String?)?.trim() ?? '';
    final planId = (payment['planId'] as String?)?.trim() ?? '';
    final planName = (payment['planName'] as String?)?.trim() ?? vipPlanTitle(planId);
    final kindLabel = vipPaymentKindLabel(payment['kind'] as String?);
    final status = (payment['status'] as String?)?.trim().toUpperCase() ?? '';
    final amountLabel = (payment['amountLabel'] as String?)?.trim() ?? '';
    final date = vipPaymentDateLabel(payment);
    final period = vipPaymentPeriodLabel(payment);
    final reference = (payment['reference'] as String?)?.trim() ?? '';
    final failureReason = (payment['failureReason'] as String?)?.trim() ?? '';
    final color = vipPlanColor(planId);

    return Container(
      key: ValueKey('vip-payment-$id'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(vipPlanIcon(planId), color: color, size: 22),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$planName VIP \u2022 $kindLabel',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, height: 1.25),
                    ),
                    const SizedBox(height: 3),
                    Text(date, style: const TextStyle(color: _muted, fontSize: 11.5)),
                    if (period.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text('Period: $period', style: const TextStyle(color: _muted, fontSize: 11.5)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(amountLabel, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  const SizedBox(height: 5),
                  WalletStatusChip(status: status, label: vipPaymentStatusLabel(status)),
                ],
              ),
            ],
          ),
          if (reference.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Ref $reference',
              style: const TextStyle(color: _muted, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ],
          if (failureReason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              failureReason,
              style: const TextStyle(color: _danger, fontSize: 12, fontWeight: FontWeight.w700, height: 1.35),
            ),
          ],
          if (status == 'PENDING') ...[
            const SizedBox(height: 6),
            const Text(
              'Waiting for Stripe payment confirmation. This payment is not counted as paid and VIP is not active yet.',
              style: TextStyle(color: Color(0xFF8A5300), fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.35),
            ),
          ],
        ],
      ),
    );
  }
}

/// Value row used inside white cards (subscription management details).
class VipDetailRow extends StatelessWidget {
  const VipDetailRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.icon,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: _muted),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: _muted, fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: valueColor),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small section heading with optional trailing action.
class VipSectionHeader extends StatelessWidget {
  const VipSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.35)),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

String vipPlanBenefitTitle(String key) {
  switch (key.trim().toLowerCase()) {
    case 'vip_badge':
      return 'VIP badge';
    case 'visibility_boost':
      return 'Profile visibility boost';
    case 'advanced_discovery_filters':
      return 'Advanced discovery filters';
    case 'profile_customisation':
      return 'Additional profile customisation';
    case 'exclusive_gifts':
      return 'Exclusive gifts';
    case 'daily_matching':
      return 'Additional daily matching opportunities';
    default:
      return key;
  }
}

Color vipBenefitAccent(List<String> availablePlanIds) {
  if (availablePlanIds.contains('premium') && availablePlanIds.length == 1) {
    return vipPremiumColor;
  }
  if (availablePlanIds.isNotEmpty && !availablePlanIds.contains('silver')) {
    return vipGoldColor;
  }
  return _primary;
}
