import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/vip_helpers.dart';

const _border = Color(0xFFE6E8EF);
const _muted = Color(0xFF777C86);

/// Reusable VIP badge pill for Profile, User Profile and Discovery cards.
class VipBadgePill extends StatelessWidget {
  const VipBadgePill({
    super.key,
    required this.planId,
    this.label,
    this.compact = false,
  });

  final String? planId;
  final String? label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final normalized = (planId ?? '').trim().toUpperCase();
    if (normalized.isEmpty || normalized == 'FREE') return const SizedBox.shrink();
    final color = vipPlanColor(normalized);
    final text = (label ?? '').trim().isNotEmpty ? label!.trim() : '$normalized VIP';
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 3 : 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(vipPlanIcon(normalized), size: compact ? 13 : 15, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: compact ? 11 : 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Inline status/error notice banner matching Pulse's wallet notices.
class VipNoticeBanner extends StatelessWidget {
  const VipNoticeBanner({
    super.key,
    required this.message,
    this.title,
    this.isError = false,
    this.onDismiss,
  });

  final String message;
  final String? title;
  final bool isError;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final bg = isError ? const Color(0xFFFFF1F1) : const Color(0xFFFFF8E6);
    final border = isError ? const Color(0xFFF3C4C4) : const Color(0xFFF2DC9B);
    final fg = isError ? const Color(0xFF9E2A2B) : const Color(0xFF8A5B00);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            size: 19,
            color: fg,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null && title!.trim().isNotEmpty) ...[
                  Text(
                    title!,
                    style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(message, style: TextStyle(color: fg, fontSize: 12.5, height: 1.35)),
              ],
            ),
          ),
          if (onDismiss != null)
            IconButton(
              onPressed: onDismiss,
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close_rounded, size: 18, color: fg),
            ),
        ],
      ),
    );
  }
}

/// Subscription plan card for Page 43 (Basic, Silver, Gold, Premium).
class VipPlanCard extends StatelessWidget {
  const VipPlanCard({
    super.key,
    required this.plan,
    required this.onSelect,
    this.busy = false,
    this.enabled = true,
  });

  final Map<String, dynamic> plan;
  final VoidCallback? onSelect;
  final bool busy;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final id = (plan['id'] as String? ?? 'BASIC').toUpperCase();
    final name = plan['name'] as String? ?? id;
    final tagline = plan['tagline'] as String? ?? '';
    final priceLabel = plan['priceLabel'] as String? ?? vipFormatUsd((plan['priceCents'] as num?)?.toInt() ?? 0);
    final popular = plan['popular'] == true;
    final isCurrent = plan['isCurrent'] == true;
    final isUpgrade = plan['isUpgrade'] == true;
    final isDowngrade = plan['isDowngrade'] == true;
    final highlights = (plan['highlights'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList();
    final gradient = vipPlanGradient(id);
    final accent = vipPlanColor(id);

    final String buttonLabel;
    if (isCurrent) {
      buttonLabel = 'Current plan';
    } else if (isUpgrade) {
      buttonLabel = 'Upgrade to $name';
    } else if (isDowngrade) {
      buttonLabel = 'Lower tier';
    } else {
      buttonLabel = 'Choose $name';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isCurrent
              ? accent
              : popular
                  ? const Color(0xFFE5A922)
                  : _border,
          width: isCurrent || popular ? 1.8 : 1,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x0D1B1D25), blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradient,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(vipPlanIcon(id), color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 19,
                            ),
                          ),
                          if (popular)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Most popular',
                                style: TextStyle(
                                  color: accent,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                          if (isCurrent)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'Active',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (tagline.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          tagline,
                          style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.25),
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
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                      ),
                    ),
                    const Text(
                      '/ 30 days',
                      style: TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final line in highlights) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 17, color: accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          line,
                          style: const TextStyle(fontSize: 13.5, height: 1.35, color: Color(0xFF2B2F38)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: (!enabled || isCurrent || isDowngrade || busy) ? null : onSelect,
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    textStyle: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  child: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(buttonLabel),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Page 44 benefit card with unlock badge and tier comparison chips.
class VipBenefitTile extends StatelessWidget {
  const VipBenefitTile({super.key, required this.benefit});

  final Map<String, dynamic> benefit;

  @override
  Widget build(BuildContext context) {
    final title = benefit['title'] as String? ?? 'Benefit';
    final description = benefit['description'] as String? ?? '';
    final unlocked = benefit['unlocked'] == true;
    final availability = vipAsMap(benefit['availability']) ?? const {};
    final details = vipAsMap(benefit['planDetails']) ?? const {};
    final iconColor = unlocked ? const Color(0xFF1E8E55) : const Color(0xFF6C63FF);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: unlocked ? const Color(0xFFB5E2C9) : _border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(vipBenefitIcon(benefit['icon'] as String?), color: iconColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: const TextStyle(color: _muted, fontSize: 12.8, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: unlocked ? const Color(0xFFE3F7EC) : const Color(0xFFF1F2F6),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  unlocked ? 'Unlocked' : 'Locked',
                  style: TextStyle(
                    color: unlocked ? const Color(0xFF1E8E55) : const Color(0xFF6B7280),
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final planId in const ['BASIC', 'SILVER', 'GOLD', 'PREMIUM'])
                _PlanAvailabilityChip(
                  planId: planId,
                  included: availability[planId] == true,
                  detail: details[planId] as String?,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlanAvailabilityChip extends StatelessWidget {
  const _PlanAvailabilityChip({
    required this.planId,
    required this.included,
    this.detail,
  });

  final String planId;
  final bool included;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final label = '${planId[0]}${planId.substring(1).toLowerCase()}';
    final color = included ? vipPlanColor(planId) : const Color(0xFF9CA3AF);
    final text = included && detail != null && detail!.isNotEmpty && detail != 'Included'
        ? '$label: $detail'
        : label;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: included ? color.withValues(alpha: 0.11) : const Color(0xFFF5F6F8),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: included ? color.withValues(alpha: 0.32) : const Color(0xFFE5E7EB),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            included ? Icons.check_rounded : Icons.remove_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 3),
          Text(
            text,
            style: TextStyle(
              color: included ? color : const Color(0xFF6B7280),
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// Page 45 payment history row with status, reference and copy action.
class VipPaymentTile extends StatelessWidget {
  const VipPaymentTile({super.key, required this.payment});

  final Map<String, dynamic> payment;

  @override
  Widget build(BuildContext context) {
    final planName = payment['planName'] as String? ?? 'VIP';
    final kind = vipPaymentKindLabel(payment['kind'] as String?);
    final status = payment['status'] as String? ?? 'PENDING';
    final statusColor = vipPaymentStatusColor(status);
    final amountLabel = payment['amountLabel'] as String? ??
        vipFormatUsd((payment['amountCents'] as num?)?.toInt() ?? 0);
    final provider = vipProviderLabel(payment['provider'] as String?);
    final reference = payment['reference'] as String? ?? '';
    final date = vipFormatDate(payment['paidAt'] ?? payment['createdAt']);
    final failureReason = payment['failureReason'] as String?;

    return Container(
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
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$planName VIP · $kind',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$provider · $date',
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    amountLabel,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      vipPaymentStatusLabel(status),
                      style: TextStyle(color: statusColor, fontWeight: FontWeight.w800, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (reference.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Ref: $reference',
                    style: const TextStyle(color: _muted, fontSize: 11.5, fontFamily: 'monospace'),
                  ),
                ),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: reference));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Payment reference copied.')),
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Icon(Icons.copy_rounded, size: 15, color: _muted),
                  ),
                ),
              ],
            ),
          ],
          if (failureReason != null && failureReason.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              failureReason,
              style: const TextStyle(color: Color(0xFF9E2A2B), fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class VipErrorState extends StatelessWidget {
  const VipErrorState({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 46, color: Color(0xFF9A90CF)),
            const SizedBox(height: 12),
            const Text('Could not load VIP membership', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class VipEmptyState extends StatelessWidget {
  const VipEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 32, color: const Color(0xFF9A90CF)),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 4),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.35)),
        ],
      ),
    );
  }
}
