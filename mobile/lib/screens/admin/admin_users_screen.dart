import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/pulse_api.dart';
import '../../utils/economy_helpers.dart';
import 'admin_dashboard_screen.dart';
import 'admin_user_detail_sheet.dart';

/// Admin: search and filter users, inspect balances/KYC and open the user
/// management sheet for adjustments, suspension/bans and role changes.
class AdminUsersTab extends StatefulWidget {
  const AdminUsersTab({super.key});

  @override
  State<AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<AdminUsersTab> {
  final _search = TextEditingController();
  String _role = '';
  String _status = '';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().adminUsers(
            q: _search.text,
            role: _role,
            status: _status,
            take: 40,
          );
      if (!mounted) return;
      setState(() {
        _items = mapListOf(data['items']);
        _count = intOf(data['count']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = pulseErrorMessage(e, fallback: 'Could not load users.');
      });
    }
  }

  Future<void> _manage(Map<String, dynamic> user) async {
    final id = stringOrNull(user['id']) ?? stringOrNull(user['username']) ?? '';
    if (id.isEmpty) return;
    final changed = await showAdminUserSheet(context, id);
    if (changed == true && mounted) await _load();
  }

  void _setRole(String role) {
    if (_role == role) return;
    setState(() => _role = role);
    _load();
  }

  void _setStatus(String status) {
    if (_status == status) return;
    setState(() => _status = status);
    _load();
  }

  Widget _filterChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        key: key,
        label: Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
        selected: selected,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onSelected: (_) => onTap(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('admin-users-search'),
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _load(),
                      decoration: const InputDecoration(
                        hintText: 'Search username, email or name',
                        prefixIcon: Icon(Icons.search_rounded, size: 20),
                        border: OutlineInputBorder(),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    key: const ValueKey('admin-users-search-submit'),
                    tooltip: 'Search',
                    onPressed: _load,
                    icon: const Icon(Icons.arrow_forward_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip(
                      key: const ValueKey('admin-users-role-ALL'),
                      label: 'All roles',
                      selected: _role.isEmpty,
                      onTap: () => _setRole(''),
                    ),
                    _filterChip(
                      key: const ValueKey('admin-users-role-ADMIN'),
                      label: 'Admins',
                      selected: _role == 'ADMIN',
                      onTap: () => _setRole('ADMIN'),
                    ),
                    _filterChip(
                      key: const ValueKey('admin-users-role-USER'),
                      label: 'Members',
                      selected: _role == 'USER',
                      onTap: () => _setRole('USER'),
                    ),
                    const SizedBox(width: 4),
                    Container(width: 1, height: 22, color: adminCardBorder),
                    const SizedBox(width: 10),
                    _filterChip(
                      key: const ValueKey('admin-users-status-ALL'),
                      label: 'All statuses',
                      selected: _status.isEmpty,
                      onTap: () => _setStatus(''),
                    ),
                    _filterChip(
                      key: const ValueKey('admin-users-status-ACTIVE'),
                      label: 'Active',
                      selected: _status == 'ACTIVE',
                      onTap: () => _setStatus('ACTIVE'),
                    ),
                    _filterChip(
                      key: const ValueKey('admin-users-status-SUSPENDED'),
                      label: 'Suspended',
                      selected: _status == 'SUSPENDED',
                      onTap: () => _setStatus('SUSPENDED'),
                    ),
                    _filterChip(
                      key: const ValueKey('admin-users-status-BANNED'),
                      label: 'Banned',
                      selected: _status == 'BANNED',
                      onTap: () => _setStatus('BANNED'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          if (_error != null)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(14)),
              child: Text(_error!, style: const TextStyle(color: Color(0xFFD93025), fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          if (_items.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: adminCardBorder),
              ),
              child: const Text('No users match this search.', textAlign: TextAlign.center, style: TextStyle(color: adminMuted, fontWeight: FontWeight.w700)),
            )
          else ...[
            Text('Showing $_count user${_count == 1 ? '' : 's'}', style: const TextStyle(color: adminMuted, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final user in _items) ...[
              _UserCard(user: user, onManage: () => _manage(user)),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.user, required this.onManage});

  final Map<String, dynamic> user;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final username = stringOrNull(user['username']) ?? 'user';
    final displayName = stringOrNull(user['displayName']) ?? stringOrNull(user['fullName']) ?? username;
    final role = stringOrNull(user['role']) ?? 'USER';
    final status = stringOrNull(user['status']) ?? 'ACTIVE';
    final gender = stringOrNull(user['gender']) ?? '—';
    final kyc = stringOrNull(user['kycStatus']);
    final coins = intOf(user['coinBalance']);
    final diamonds = intOf(user['diamondBalance']);
    final pending = intOf(user['diamondPending']);
    final userId = stringOrNull(user['id']) ?? username;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: adminCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$displayName  @$username',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: adminInk),
                ),
              ),
              if (role == 'ADMIN')
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xFFFFF8D6), borderRadius: BorderRadius.circular(999)),
                  child: const Text('ADMIN', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF6B4A00))),
                ),
              if (status != 'ACTIVE')
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(999)),
                  child: Text(status, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFFD93025))),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '$gender${stringOrNull(user['country']) != null ? ' \u2022 ${user['country']}' : ''} \u2022 KYC ${kyc == null ? 'not submitted' : kycStatusLabel(kyc).toLowerCase()} \u2022 ${intOf(user['withdrawals'])} withdrawal${intOf(user['withdrawals']) == 1 ? '' : 's'}',
            style: const TextStyle(color: adminMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _Pill(icon: Icons.toll_rounded, text: '${formatDiamonds(coins)} coins', color: const Color(0xFF1577B5)),
              _Pill(icon: Icons.diamond_rounded, text: '${formatDiamonds(diamonds)} diamonds', color: const Color(0xFFD99700)),
              if (pending > 0) _Pill(icon: Icons.hourglass_top_rounded, text: '${formatDiamonds(pending)} pending', color: const Color(0xFFB26A00)),
              _Pill(icon: Icons.trending_up_rounded, text: 'earned ${formatDiamonds(intOf(user['lifetimeEarned']))}', color: const Color(0xFF1F8A5B)),
              _Pill(icon: Icons.payments_outlined, text: 'paid out ${formatDiamonds(intOf(user['lifetimeWithdrawn']))}', color: const Color(0xFF6B4A00)),
            ],
          ),
          if (status != 'DELETED') ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                key: ValueKey('admin-user-manage-$userId'),
                onPressed: onManage,
                icon: const Icon(Icons.manage_accounts_outlined, size: 16),
                label: const Text('View & manage'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
