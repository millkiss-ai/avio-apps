import 'package:flutter/material.dart';

import '../utils/economy_helpers.dart';

const _tileBorder = Color(0xFFE2ECF6);
const _tileInk = Color(0xFF142133);
const _tileMuted = Color(0xFF777C86);

/// One row in the diamond ledger. Shared by the diamonds wallet and the
/// diamond transactions history screen.
class DiamondTransactionTile extends StatelessWidget {
  const DiamondTransactionTile({super.key, required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final type = stringOrNull(item['type']);
    final amount = intOf(item['amount']);
    final credit = amount >= 0;
    final color = credit ? const Color(0xFF1F8A5B) : const Color(0xFFD93025);
    final description = stringOrNull(item['description']);
    final counterparty = item['counterparty'] is Map ? mapOf(item['counterparty']) : null;
    final counterpartyName = counterparty == null
        ? null
        : stringOrNull(counterparty['displayName']) ?? stringOrNull(counterparty['username']);
    final line = description ?? (counterpartyName != null ? 'From $counterpartyName' : diamondTypeLabel(type));
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _tileBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: credit ? const Color(0xFFEAF7EF) : const Color(0xFFFDECEA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(diamondTypeIcon(type), size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  diamondTypeLabel(type),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: _tileInk),
                ),
                if (line.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(line, style: const TextStyle(color: _tileMuted, fontSize: 12, height: 1.35)),
                ],
                const SizedBox(height: 3),
                Text(
                  formatEconomyDate(item['createdAt']),
                  style: const TextStyle(color: _tileMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${credit ? '+' : ''}${formatDiamonds(amount)}',
                style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 14),
              ),
              const SizedBox(height: 2),
              const Text('diamonds', style: TextStyle(color: _tileMuted, fontSize: 10.5)),
            ],
          ),
        ],
      ),
    );
  }
}
