import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../utils/vip_helpers.dart';
import '../widgets/vip_widgets.dart';
import 'vip_membership_screen.dart';

const _bg = Color(0xFFF6F7FB);
const _border = Color(0xFFE6E8EF);
const _muted = Color(0xFF777C86);

/// Page 44 — VIP Benefits: lists all 6 possible benefits with plan comparison
/// chips, live unlock status, exclusive gift previews and interactive profile
/// theme/frame customisation.
class VipBenefitsScreen extends StatefulWidget {
  const VipBenefitsScreen({super.key});

  @override
  State<VipBenefitsScreen> createState() => _VipBenefitsScreenState();
}

class _VipBenefitsScreenState extends State<VipBenefitsScreen> {
  bool _loading = true;
  bool _loadedOnce = false;
  bool _savingCustomisation = false;
  String? _error;
  String? _actionError;
  String _currentPlanName = 'Free';
  String? _currentPlanId;
  List<Map<String, dynamic>> _benefits = const [];
  List<Map<String, dynamic>> _themes = const [];
  List<Map<String, dynamic>> _frames = const [];
  List<Map<String, dynamic>> _exclusiveGifts = const [];
  String _selectedTheme = 'default';
  String _selectedFrame = 'none';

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
      final data = await context.read<PulseApi>().getVipBenefits();
      if (!mounted) return;
      final customisation = vipAsMap(data['customisation']) ?? const {};
      setState(() {
        _currentPlanId = data['currentPlanId'] as String?;
        _currentPlanName = data['currentPlanName'] as String? ?? 'Free';
        _benefits = vipAsMapList(data['benefits']);
        _themes = vipAsMapList(customisation['themes']);
        _frames = vipAsMapList(customisation['frames']);
        _selectedTheme = customisation['currentTheme'] as String? ?? 'default';
        _selectedFrame = customisation['currentFrame'] as String? ?? 'none';
        _exclusiveGifts = vipAsMapList(data['exclusiveGifts']);
        _error = null;
        _actionError = null;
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

  Future<void> _applyCustomisation({String? themeId, String? frameId}) async {
    if (_savingCustomisation) return;
    setState(() {
      _savingCustomisation = true;
      _actionError = null;
    });
    try {
      final result = await context.read<PulseApi>().updateVipCustomisation(
            profileTheme: themeId,
            profileFrame: frameId,
          );
      if (!mounted) return;
      setState(() {
        _selectedTheme = result['profileTheme'] as String? ?? _selectedTheme;
        _selectedFrame = result['profileFrame'] as String? ?? _selectedFrame;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile customisation saved.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _actionError = pulseErrorMessage(e, fallback: 'Could not update profile customisation.');
      });
    } finally {
      if (mounted) setState(() => _savingCustomisation = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('VIP benefits', style: TextStyle(fontWeight: FontWeight.w900)),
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
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Current tier',
                        style: TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      if (_currentPlanId != null)
                        VipBadgePill(planId: _currentPlanId, label: '$_currentPlanName VIP')
                      else
                        const Text(
                          'Free member',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                        ),
                    ],
                  ),
                ),
                FilledButton.tonal(
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const VipMembershipScreen()),
                    );
                    if (mounted) await _load();
                  },
                  child: Text(_currentPlanId == null ? 'View plans' : 'Upgrade'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_actionError != null)
            VipNoticeBanner(
              message: _actionError!,
              isError: true,
              onDismiss: () => setState(() => _actionError = null),
            ),
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'What VIP unlocks',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
            ),
          ),
          for (final benefit in _benefits) VipBenefitTile(benefit: benefit),
          if (_themes.isNotEmpty || _frames.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildCustomisationCard(),
          ],
          if (_exclusiveGifts.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildExclusiveGiftsCard(),
          ],
        ],
      ),
    );
  }

  Widget _buildCustomisationCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.palette_outlined, size: 20, color: Color(0xFF6C63FF)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Profile customisation',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Choose a profile theme and avatar frame unlocked by your membership tier.',
            style: TextStyle(color: _muted, fontSize: 12.5, height: 1.35),
          ),
          if (_themes.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Profile theme', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _themes.map((theme) {
                final id = theme['id'] as String? ?? 'default';
                final label = theme['label'] as String? ?? id;
                final unlocked = theme['unlocked'] == true;
                final minPlan = theme['minimumPlanId'] as String?;
                final selected = id == _selectedTheme;
                final swatch = vipParseHexColor(theme['primaryHex'] as String?);
                return ChoiceChip(
                  selected: selected,
                  avatar: CircleAvatar(backgroundColor: swatch, radius: 7),
                  label: Text(unlocked ? label : '$label (${minPlan ?? 'VIP'})'),
                  onSelected: _savingCustomisation
                      ? null
                      : (_) {
                          if (!unlocked) {
                            setState(() {
                              _actionError = '$label requires ${minPlan ?? 'VIP'} membership or higher.';
                            });
                            return;
                          }
                          _applyCustomisation(themeId: id);
                        },
                );
              }).toList(),
            ),
          ],
          if (_frames.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Avatar frame', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _frames.map((frame) {
                final id = frame['id'] as String? ?? 'none';
                final label = frame['label'] as String? ?? id;
                final unlocked = frame['unlocked'] == true;
                final minPlan = frame['minimumPlanId'] as String?;
                final selected = id == _selectedFrame;
                final color = vipParseHexColor(frame['colorHex'] as String?);
                return ChoiceChip(
                  selected: selected,
                  avatar: Icon(
                    unlocked ? Icons.radio_button_checked_rounded : Icons.lock_outline_rounded,
                    size: 16,
                    color: unlocked ? color : _muted,
                  ),
                  label: Text(unlocked ? label : '$label (${minPlan ?? 'VIP'})'),
                  onSelected: _savingCustomisation
                      ? null
                      : (_) {
                          if (!unlocked) {
                            setState(() {
                              _actionError = '$label requires ${minPlan ?? 'VIP'} membership or higher.';
                            });
                            return;
                          }
                          _applyCustomisation(frameId: id);
                        },
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExclusiveGiftsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.card_giftcard_rounded, size: 20, color: Color(0xFFC98A00)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Exclusive VIP gifts',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final gift in _exclusiveGifts) ...[
            Row(
              children: [
                Text(gift['emoji'] as String? ?? '🎁', style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        gift['name'] as String? ?? 'Gift',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                      Text(
                        gift['note'] as String? ?? '',
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: gift['unlocked'] == true
                        ? const Color(0xFFE3F7EC)
                        : const Color(0xFFF1F2F6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    gift['unlocked'] == true
                        ? 'Unlocked'
                        : '${gift['minimumPlanId'] ?? 'GOLD'}+',
                    style: TextStyle(
                      color: gift['unlocked'] == true
                          ? const Color(0xFF1E8E55)
                          : const Color(0xFF6B7280),
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
            if (gift != _exclusiveGifts.last) const Divider(height: 16, color: _border),
          ],
        ],
      ),
    );
  }
}
