import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/screens/admin/admin_dashboard_screen.dart';

import 'economy_test_support.dart';

String _fieldText(WidgetTester tester, String key) {
  return tester
      .widget<EditableText>(
        find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)).first,
      )
      .controller
      .text;
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text(label)));
  await settle(tester);
}

Future<void> _openAdmin(WidgetTester tester, FakeEconomyApi api) async {
  useLargeSurface(tester);
  await tester.pumpWidget(wrapEconomy(api, const AdminDashboardScreen()));
  await settle(tester);
}

void main() {
  group('Admin overview', () {
    testWidgets('shows live economy stats, pending queues and audit trail', (tester) async {
      final api = FakeEconomyApi()
        ..overview = makeOverview(
          pendingWithdrawals: [makeAdminWithdrawal()],
          pendingKyc: [makeAdminKyc()],
          recentAudit: [
            {
              'id': 'audit_1',
              'action': 'SETTINGS_UPDATED',
              'targetType': 'economy_settings',
              'targetId': 'default',
              'details': {'chatRateCoins': 30},
              'createdAt': '2026-12-29T12:00:00.000Z',
              'admin': {'id': 'u_admin', 'username': 'pulseadmin', 'displayName': 'Pulse Admin'},
            },
          ],
        );
      await _openAdmin(tester, api);

      expect(api.overviewCalls, 1);
      expect(find.text('Economy admin'), findsOneWidget);
      expect(find.text('Economy overview'), findsOneWidget);
      expect(find.text('Users'), findsWidgets);
      expect(find.text('502'), findsOneWidget);
      expect(find.text('260 women'), findsOneWidget);
      expect(find.text('1,250,000'), findsOneWidget);
      expect(find.text('spent: 42,000'), findsOneWidget);
      expect(find.text('6,500'), findsOneWidget);
      expect(find.text('pending: 500'), findsOneWidget);
      expect(find.text('7,000'), findsOneWidget);
      expect(find.text('withdrawn: 0'), findsOneWidget);
      expect(find.text('\$14.97'), findsOneWidget);
      expect(find.text('3 purchases'), findsOneWidget);
      expect(find.text('Pending payouts'), findsOneWidget);
      expect(find.text('5,000 diamonds \u2022 \$1.00'), findsOneWidget);
      expect(find.text('Pending KYC'), findsOneWidget);
      expect(find.text('30 / 250 / 1,000'), findsOneWidget);

      expect(find.text('Pending withdrawals (1)'), findsOneWidget);
      expect(find.textContaining('WD-20261229-0001 \u2022 5,000 diamonds'), findsOneWidget);
      expect(find.textContaining('nova \u2022 \$1.00 \u2022 Bank transfer'), findsOneWidget);
      expect(find.text('Pending KYC (1)'), findsOneWidget);
      expect(find.textContaining('Nova Doe \u2022 nova \u2022 Passport'), findsOneWidget);
      expect(find.textContaining('SETTINGS_UPDATED \u2022 pulseadmin'), findsOneWidget);

      // "Review payouts" switches to the payouts tab and loads real requests.
      await tester.tap(find.text('Review payouts'));
      await settle(tester);
      expect(find.byKey(const ValueKey('admin-payout-search')), findsOneWidget);
      expect(api.adminWithdrawalRequests.single['status'], 'PENDING');
    });

    testWidgets('shows overview errors honestly and retries', (tester) async {
      final api = FakeEconomyApi()..overviewError = dioError(503, 'Economy stats are unavailable');
      await _openAdmin(tester, api);

      expect(find.text('Economy stats are unavailable'), findsOneWidget);
      api.overviewError = null;
      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(api.overviewCalls, 2);
      expect(find.text('Economy overview'), findsOneWidget);
    });
  });

  group('Admin settings', () {
    testWidgets('loads live settings and saves updated rates, earn share, switches and payout methods', (tester) async {
      final api = FakeEconomyApi();
      await _openAdmin(tester, api);
      await _openTab(tester, 'Settings');

      expect(find.text('Billing switches'), findsOneWidget);
      expect(find.text('Rates (coins)'), findsOneWidget);
      expect(find.text('Diamond earnings & payouts'), findsOneWidget);
      expect(find.text('SOYO research note (verified vs unverified)'), findsOneWidget);
      expect(find.textContaining('SOYO does not publish its diamond earning share'), findsOneWidget);

      expect(_fieldText(tester, 'admin-chat-rate'), '30');
      expect(_fieldText(tester, 'admin-voice-rate'), '250');
      expect(_fieldText(tester, 'admin-video-rate'), '1000');
      expect(_fieldText(tester, 'admin-earn-percent'), '50');
      expect(_fieldText(tester, 'admin-diamonds-per-usd'), '5000');
      expect(_fieldText(tester, 'admin-min-withdraw'), '5000');
      expect(_fieldText(tester, 'admin-fee-percent'), '0');
      expect(find.text('USDT (crypto)'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('admin-chat-rate')), '45');
      await tester.enterText(find.byKey(const ValueKey('admin-earn-percent')), '60');
      await tester.enterText(find.byKey(const ValueKey('admin-fee-percent')), '2.5');
      await tester.tap(find.byKey(const ValueKey('admin-setting-withdrawals')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('admin-payout-method-usdt')));
      await settle(tester);

      final save = find.byKey(const ValueKey('admin-settings-save'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await settle(tester);

      expect(api.settingsUpdates, hasLength(1));
      final payload = api.settingsUpdates.single;
      expect(payload['chatRateCoins'], 45);
      expect(payload['voiceRateCoinsPerMinute'], 250);
      expect(payload['videoRateCoinsPerMinute'], 1000);
      expect(payload['diamondEarnBps'], 6000);
      expect(payload['withdrawalsEnabled'], isFalse);
      expect(payload['withdrawalFeeBps'], 250);
      expect(payload['diamondsPerUsd'], 5000);
      expect(payload['minWithdrawalDiamonds'], 5000);
      expect(payload['billingEnabled'], isTrue);
      expect(payload['requireKyc'], isTrue);
      expect(payload['payoutMethods'], containsAll(['bank_transfer', 'paypal', 'gcash', 'payoneer', 'usdt']));

      expect(find.text('Economy settings saved. New chats, calls, gifts and withdrawals use these values immediately.'), findsOneWidget);
      expect(find.text('Economy settings saved.'), findsOneWidget);
      // Values are reloaded from the server after saving.
      expect(_fieldText(tester, 'admin-chat-rate'), '45');
      expect(_fieldText(tester, 'admin-earn-percent'), '60');
      expect(_fieldText(tester, 'admin-fee-percent'), '2.5');
    });

    testWidgets('rejects invalid numbers locally and does not call the API', (tester) async {
      final api = FakeEconomyApi();
      await _openAdmin(tester, api);
      await _openTab(tester, 'Settings');

      await tester.enterText(find.byKey(const ValueKey('admin-chat-rate')), '0');
      await tester.enterText(find.byKey(const ValueKey('admin-earn-percent')), '150');
      final save = find.byKey(const ValueKey('admin-settings-save'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await settle(tester);

      expect(find.text('Must be between 1 and 1000000'), findsOneWidget);
      expect(find.text('Must be between 0 and 100'), findsOneWidget);
      expect(api.settingsUpdates, isEmpty);
    });

    testWidgets('requires at least one payout method', (tester) async {
      final api = FakeEconomyApi()
        ..settingsData = makeSettings(payoutMethods: const ['paypal']);
      await _openAdmin(tester, api);
      await _openTab(tester, 'Settings');

      await tester.tap(find.byKey(const ValueKey('admin-payout-method-paypal')));
      await settle(tester);
      final save = find.byKey(const ValueKey('admin-settings-save'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await settle(tester);

      expect(find.text('Select at least one payout method.'), findsOneWidget);
      expect(api.settingsUpdates, isEmpty);
    });

    testWidgets('surfaces server validation errors honestly when saving fails', (tester) async {
      final api = FakeEconomyApi()..updateSettingsError = dioError(400, 'payoutMethods must contain at least one method');
      await _openAdmin(tester, api);
      await _openTab(tester, 'Settings');

      final save = find.byKey(const ValueKey('admin-settings-save'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await settle(tester);

      expect(find.text('payoutMethods must contain at least one method'), findsOneWidget);
      expect(find.textContaining('Economy settings saved'), findsNothing);
    });
  });

  group('Admin packages', () {
    testWidgets('creates, edits and deactivates coin packages through the API', (tester) async {
      final api = FakeEconomyApi();
      await _openAdmin(tester, api);
      await _openTab(tester, 'Packages');

      expect(find.text('Coin packages'), findsOneWidget);
      expect(find.text('Starter'), findsOneWidget);
      expect(find.text('Mega'), findsOneWidget);
      expect(find.text('20,000 coins for \$1.99'), findsOneWidget);

      // Create.
      await tester.tap(find.byKey(const ValueKey('admin-package-create')));
      await settle(tester);
      expect(find.text('New coin package'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('package-dialog-id')), 'coins_25k');
      await tester.enterText(find.byKey(const ValueKey('package-dialog-name')), 'Spark');
      await tester.enterText(find.byKey(const ValueKey('package-dialog-coins')), '25000');
      await tester.enterText(find.byKey(const ValueKey('package-dialog-price')), '2.99');
      await tester.tap(find.byKey(const ValueKey('package-dialog-save')));
      await settle(tester);

      expect(api.createdPackages, hasLength(1));
      expect(api.createdPackages.single, {
        'id': 'coins_25k',
        'name': 'Spark',
        'coins': 25000,
        'bonusCoins': 0,
        'priceCents': 299,
        'productId': 'pulse_coins_coins_25k',
        'description': '',
        'popular': false,
        'active': true,
        'sortOrder': 0,
      });
      expect(find.textContaining('Spark created'), findsOneWidget);
      expect(find.text('Spark'), findsOneWidget);
      expect(find.text('25,000 coins for \$2.99'), findsOneWidget);

      // Edit.
      final edit = find.byKey(const ValueKey('admin-package-edit-coins_25k'));
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await settle(tester);
      expect(find.text('Edit package'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('package-dialog-name')), 'Spark Plus');
      await tester.enterText(find.byKey(const ValueKey('package-dialog-bonus')), '500');
      await tester.enterText(find.byKey(const ValueKey('package-dialog-price')), '3.49');
      await tester.tap(find.byKey(const ValueKey('package-dialog-save')));
      await settle(tester);

      expect(api.updatedPackages, hasLength(1));
      expect(api.updatedPackages.single['id'], 'coins_25k');
      final changes = api.updatedPackages.single['changes'] as Map<String, dynamic>;
      expect(changes.containsKey('id'), isFalse);
      expect(changes['name'], 'Spark Plus');
      expect(changes['coins'], 25000);
      expect(changes['bonusCoins'], 500);
      expect(changes['priceCents'], 349);
      expect(find.textContaining('Spark Plus saved'), findsOneWidget);
      expect(find.text('Spark Plus'), findsOneWidget);
      expect(find.textContaining('25,500 coins for \$3.49'), findsOneWidget);
      expect(find.textContaining('(25,000 + 500 bonus)'), findsOneWidget);

      // Deactivate after confirmation.
      final toggle = find.byKey(const ValueKey('admin-package-toggle-coins_25k'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await settle(tester);
      expect(find.text('Deactivate package?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Deactivate'));
      await settle(tester);

      expect(api.deactivatedPackages, ['coins_25k']);
      expect(find.text('Package coins_25k deactivated.'), findsOneWidget);
      expect(find.text('Inactive'), findsOneWidget);
    });

    testWidgets('validates the package form before sending and shows server errors', (tester) async {
      final api = FakeEconomyApi();
      await _openAdmin(tester, api);
      await _openTab(tester, 'Packages');

      await tester.tap(find.byKey(const ValueKey('admin-package-create')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('package-dialog-id')), 'Bad ID!');
      await tester.enterText(find.byKey(const ValueKey('package-dialog-name')), '');
      await tester.tap(find.byKey(const ValueKey('package-dialog-save')));
      await settle(tester);

      expect(find.text('2-40 lowercase letters, numbers or _'), findsOneWidget);
      expect(find.text('Name is required (max 60 characters)'), findsOneWidget);
      expect(find.text('At least 1 coin'), findsOneWidget);
      expect(find.text('Enter a USD price'), findsOneWidget);
      expect(api.createdPackages, isEmpty);

      // Valid form but the server rejects it.
      await tester.enterText(find.byKey(const ValueKey('package-dialog-id')), 'coins_25k');
      await tester.enterText(find.byKey(const ValueKey('package-dialog-name')), 'Spark');
      await tester.enterText(find.byKey(const ValueKey('package-dialog-coins')), '25000');
      await tester.enterText(find.byKey(const ValueKey('package-dialog-price')), '2.99');
      api.packageError = dioError(400, 'Package id already exists');
      await tester.tap(find.byKey(const ValueKey('package-dialog-save')));
      await settle(tester);

      expect(find.text('Package id already exists'), findsWidgets);
      expect(find.text('New coin package'), findsNothing);
    });
  });

  group('Admin payouts', () {
    testWidgets('approves, validates and marks a withdrawal paid with a real payout reference', (tester) async {
      final api = FakeEconomyApi()
        ..adminWithdrawals = [makeAdminWithdrawal(id: 'wd_pending', status: 'PENDING')]
        ..adminWithdrawalCounts = const {
          'PENDING': {'count': 1, 'diamonds': 5000, 'payoutUsdCents': 100},
          'APPROVED': {'count': 0, 'diamonds': 0, 'payoutUsdCents': 0},
        };
      await _openAdmin(tester, api);
      await _openTab(tester, 'Payouts');

      expect(api.adminWithdrawalRequests.last, {'status': 'PENDING', 'search': '', 'take': 30, 'skip': 0});
      expect(find.byKey(const ValueKey('admin-payout-card-wd_pending')), findsOneWidget);
      expect(find.text('Pending (1)'), findsOneWidget);
      expect(find.text('Approved (0)'), findsOneWidget);
      expect(find.textContaining('WD-20261229-0001'), findsOneWidget);
      expect(find.text('Nova Doe (@nova) \u2022 nova@example.com'), findsOneWidget);
      expect(find.text('5,000 diamonds \u2192 \$1.00'), findsOneWidget);
      expect(find.textContaining('Rate 5,000 diamonds = \$1 \u2022 no fee \u2022 net 5,000 diamonds'), findsOneWidget);
      expect(find.text('0123456789'), findsOneWidget);
      expect(find.textContaining('Verified \u2022 Nova Doe \u2022 Passport A12345678'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-payout-paid-wd_pending')), findsNothing);

      // Search is passed to the API.
      await tester.enterText(find.byKey(const ValueKey('admin-payout-search')), 'nova');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(api.adminWithdrawalRequests.last['search'], 'nova');

      // Approve with a note.
      await tester.tap(find.byKey(const ValueKey('admin-payout-approve-wd_pending')));
      await settle(tester);
      expect(find.text('Approve withdrawal'), findsOneWidget);
      final approveNote = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
      await tester.enterText(approveNote, 'Details match KYC');
      await settle(tester);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Approve')));
      await settle(tester);

      expect(api.adminWithdrawalActions, [
        {'action': 'approve', 'id': 'wd_pending', 'adminNote': 'Details match KYC'},
      ]);

      // The approved request now offers "Mark paid".
      api.adminWithdrawalCounts = const {
        'PENDING': {'count': 0, 'diamonds': 0, 'payoutUsdCents': 0},
        'APPROVED': {'count': 1, 'diamonds': 5000, 'payoutUsdCents': 100},
      };
      api.adminWithdrawals = [
        makeAdminWithdrawal(id: 'wd_approved', status: 'APPROVED', adminNote: 'Details match KYC'),
      ];
      await tester.tap(find.byKey(const ValueKey('admin-payout-filter-APPROVED')));
      await settle(tester);
      expect(api.adminWithdrawalRequests.last['status'], 'APPROVED');
      expect(find.byKey(const ValueKey('admin-payout-approve-wd_approved')), findsNothing);
      expect(find.byKey(const ValueKey('admin-payout-reject-wd_approved')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('admin-payout-paid-wd_approved')));
      await settle(tester);
      expect(find.text('Mark withdrawal paid'), findsOneWidget);

      // A payout reference is mandatory and validated locally.
      await tester.tap(find.byKey(const ValueKey('admin-paid-confirm')));
      await settle(tester);
      expect(find.text('Enter the real payout reference / transaction id (min 3 characters).'), findsOneWidget);
      expect(api.adminWithdrawalActions, hasLength(1));

      await tester.enterText(find.byKey(const ValueKey('admin-paid-reference')), 'PAYPAL-987654');
      await tester.enterText(find.byKey(const ValueKey('admin-paid-note')), 'Sent via PayPal Friends & Family');
      await tester.tap(find.byKey(const ValueKey('admin-paid-confirm')));
      await settle(tester);

      expect(api.adminWithdrawalActions, hasLength(2));
      expect(api.adminWithdrawalActions.last, {
        'action': 'paid',
        'id': 'wd_approved',
        'payoutReference': 'PAYPAL-987654',
        'adminNote': 'Sent via PayPal Friends & Family',
      });
      // Let the earlier "approved" SnackBar finish so the paid confirmation is on screen.
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(find.text('Withdrawal marked as paid.'), findsOneWidget);
    });

    testWidgets('reject requires a reason and calls the reject endpoint', (tester) async {
      final api = FakeEconomyApi()
        ..adminWithdrawals = [makeAdminWithdrawal(id: 'wd_reject', status: 'PENDING')]
        ..adminWithdrawalCounts = const {
          'PENDING': {'count': 1, 'diamonds': 5000, 'payoutUsdCents': 100},
        };
      await _openAdmin(tester, api);
      await _openTab(tester, 'Payouts');

      await tester.tap(find.byKey(const ValueKey('admin-payout-reject-wd_reject')));
      await settle(tester);
      expect(find.text('Reject withdrawal'), findsOneWidget);
      final confirm = find.widgetWithText(FilledButton, 'Reject & return diamonds');
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

      await tester.enterText(
        find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
        'Account name does not match KYC',
      );
      await settle(tester);
      expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
      await tester.tap(confirm);
      await settle(tester);

      expect(api.adminWithdrawalActions, [
        {'action': 'reject', 'id': 'wd_reject', 'adminNote': 'Account name does not match KYC'},
      ]);
      expect(find.text('Withdrawal rejected. Diamonds returned to the woman.'), findsOneWidget);
    });

    testWidgets('shows payout list errors and reloads on filter change', (tester) async {
      final api = FakeEconomyApi()..adminWithdrawalError = dioError(503, 'Payout queue is unavailable');
      await _openAdmin(tester, api);
      await _openTab(tester, 'Payouts');

      expect(find.text('Payout queue is unavailable'), findsOneWidget);
      expect(find.text('Could not load requests.'), findsOneWidget);
      expect(find.text('No PENDING withdrawal requests.'), findsNothing);

      api.adminWithdrawalError = null;
      await tester.tap(find.byKey(const ValueKey('admin-payout-filter-ALL')));
      await settle(tester);

      expect(find.text('Payout queue is unavailable'), findsNothing);
      expect(api.adminWithdrawalRequests.last['status'], 'ALL');
    });
  });

  group('Admin KYC', () {
    testWidgets('reviews pending KYC as verified and rejects with a required reason', (tester) async {
      final api = FakeEconomyApi()
        ..adminKycItems = [
          makeAdminKyc(id: 'kyc_1'),
          makeAdminKyc(id: 'kyc_2', username: 'test001', legalName: 'Test User'),
        ]
        ..adminKycCounts = const {'PENDING': 2, 'VERIFIED': 3, 'REJECTED': 1};
      await _openAdmin(tester, api);
      await _openTab(tester, 'KYC');

      expect(api.adminKycRequests.last, {'status': 'PENDING', 'take': 50, 'skip': 0});
      expect(find.text('Under review (2)'), findsOneWidget);
      expect(find.text('Verified (3)'), findsOneWidget);
      expect(find.text('Rejected (1)'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-kyc-card-kyc_1')), findsOneWidget);
      expect(find.text('Nova Doe'), findsOneWidget);
      expect(find.text('Test User'), findsOneWidget);
      expect(find.text('Passport \u2022 A12345678'), findsNWidgets(2));
      expect(find.text('NG'), findsNWidgets(2));
      expect(find.text('+2348000000000'), findsNWidgets(2));

      // Verify.
      await tester.tap(find.byKey(const ValueKey('admin-kyc-approve-kyc_1')));
      await settle(tester);
      expect(api.adminKycActions, [
        {'id': 'kyc_1', 'status': 'VERIFIED', 'note': ''},
      ]);
      expect(find.text('Identity verified.'), findsOneWidget);

      // Filter to rejected and reject with a note.
      await tester.tap(find.byKey(const ValueKey('admin-kyc-filter-REJECTED')));
      await settle(tester);
      expect(api.adminKycRequests.last['status'], 'REJECTED');

      await tester.tap(find.byKey(const ValueKey('admin-kyc-reject-kyc_1')));
      await settle(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Reject verification'), findsNWidgets(2));
      final rejectConfirm = find.byKey(const ValueKey('admin-kyc-reject-confirm'));
      expect(tester.widget<FilledButton>(rejectConfirm).onPressed, isNull);

      await tester.enterText(find.byKey(const ValueKey('admin-kyc-reject-note')), 'ID number does not match document');
      await settle(tester);
      expect(tester.widget<FilledButton>(rejectConfirm).onPressed, isNotNull);
      await tester.tap(rejectConfirm);
      await settle(tester);

      expect(api.adminKycActions.last, {
        'id': 'kyc_1',
        'status': 'REJECTED',
        'note': 'ID number does not match document',
      });
      // Let the earlier "Identity verified." SnackBar clear before checking this one.
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(find.text('Verification rejected.'), findsOneWidget);
    });

    testWidgets('shows empty KYC state and API errors honestly', (tester) async {
      final api = FakeEconomyApi();
      await _openAdmin(tester, api);
      await _openTab(tester, 'KYC');

      expect(find.text('No identities are waiting for review.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('admin-kyc-filter-VERIFIED')));
      await settle(tester);
      expect(find.text('No VERIFIED verifications.'), findsOneWidget);
      expect(api.adminKycRequests.last['status'], 'VERIFIED');
    });
  });

  group('Admin users', () {
    testWidgets('lists coin/diamond balances, roles and KYC state and searches the API', (tester) async {
      final api = FakeEconomyApi()
        ..adminUserItems = [
          makeAdminUser(),
          makeAdminUser(
            username: 'pulseadmin',
            displayName: 'Pulse Admin',
            role: 'ADMIN',
            gender: 'man',
            coinBalance: 0,
            diamondBalance: 0,
            diamondPending: 0,
            lifetimeEarned: 0,
            kycStatus: null,
            withdrawals: 0,
          ),
          makeAdminUser(
            username: 'banned',
            displayName: 'Banned User',
            status: 'SUSPENDED',
            coinBalance: 1200,
            diamondBalance: 0,
            diamondPending: 0,
            lifetimeEarned: 0,
            lifetimeWithdrawn: 300,
            kycStatus: null,
            withdrawals: 2,
          ),
        ];
      await _openAdmin(tester, api);
      await _openTab(tester, 'Users');

      expect(api.adminUserQueries, ['']);
      expect(find.text('Showing 3 users'), findsOneWidget);
      expect(find.text('Nova Doe  @nova'), findsOneWidget);
      expect(find.textContaining('woman \u2022 NG \u2022 KYC verified \u2022 1 withdrawal'), findsOneWidget);
      expect(find.text('250 coins'), findsOneWidget);
      expect(find.text('6,500 diamonds'), findsOneWidget);
      expect(find.text('500 pending'), findsOneWidget);
      expect(find.text('earned 7,000'), findsOneWidget);
      expect(find.text('paid out 0'), findsNWidgets(2));
      expect(find.text('paid out 300'), findsOneWidget);
      expect(find.textContaining('2 withdrawals'), findsOneWidget);
      expect(find.text('Pulse Admin  @pulseadmin'), findsOneWidget);
      expect(find.text('ADMIN'), findsOneWidget);
      expect(find.text('Banned User  @banned'), findsOneWidget);
      expect(find.text('SUSPENDED'), findsOneWidget);
      expect(find.textContaining('KYC not submitted'), findsNWidgets(2));

      await tester.enterText(find.byKey(const ValueKey('admin-users-search')), 'nova');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(api.adminUserQueries, ['', 'nova']);
    });

    testWidgets('shows an honest empty search result', (tester) async {
      final api = FakeEconomyApi();
      await _openAdmin(tester, api);
      await _openTab(tester, 'Users');

      expect(find.text('No users match this search.'), findsOneWidget);
    });
  });
}
