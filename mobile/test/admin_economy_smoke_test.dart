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
  final tab = find.descendant(of: find.byType(TabBar), matching: find.text(label));
  await tester.ensureVisible(tab);
  await settle(tester);
  await tester.tap(tab);
  await settle(tester);
}

Future<void> _closeSnackBars(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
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

    testWidgets('filters users by role and status through the API', (tester) async {
      final api = FakeEconomyApi()..adminUserItems = [makeAdminUser()];
      await _openAdmin(tester, api);
      await _openTab(tester, 'Users');

      expect(api.adminUserFilters.first, {'q': '', 'role': '', 'status': '', 'take': 40});
      await tester.tap(find.byKey(const ValueKey('admin-users-role-ADMIN')));
      await settle(tester);
      expect(api.adminUserFilters.last, {'q': '', 'role': 'ADMIN', 'status': '', 'take': 40});

      await tester.tap(find.byKey(const ValueKey('admin-users-status-SUSPENDED')));
      await settle(tester);
      expect(api.adminUserFilters.last, {'q': '', 'role': 'ADMIN', 'status': 'SUSPENDED', 'take': 40});

      await tester.tap(find.byKey(const ValueKey('admin-users-role-ALL')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('admin-users-status-ALL')));
      await settle(tester);
      expect(api.adminUserFilters.last, {'q': '', 'role': '', 'status': '', 'take': 40});
    });

    testWidgets('opens user detail, adjusts balances and changes status and role', (tester) async {
      final api = FakeEconomyApi()
        ..adminUserItems = [makeAdminUser()]
        ..adminUserDetails['u_nova'] = makeAdminUserDetail(
          user: makeAdminUser(),
          recentCoinTransactions: [
            {
              'id': 'le_1',
              'type': 'ADJUSTMENT',
              'amount': 50,
              'balanceAfter': 300,
              'createdAt': '2026-12-29T10:00:00.000Z',
              'reference': 'admin:u_admin',
              'actor': {'id': 'u_admin', 'username': 'pulseadmin', 'displayName': 'Pulse Admin'},
            },
          ],
          recentDiamondTransactions: [makeDiamondEntry(description: 'Chat message earnings')],
          withdrawals: [makeAdminWithdrawal()],
        );
      await _openAdmin(tester, api);
      await _openTab(tester, 'Users');

      await tester.tap(find.byKey(const ValueKey('admin-user-manage-u_nova')));
      await settle(tester);

      expect(api.adminUserDetailRequests, ['u_nova']);
      expect(find.text('User management'), findsOneWidget);
      expect(find.text('Coin balance'), findsOneWidget);
      expect(find.text('Diamond balance'), findsOneWidget);
      expect(find.text('250 coins'), findsNWidgets(2));
      expect(find.textContaining('Verified \u2022 Passport \u2022 A12345678'), findsOneWidget);
      expect(find.text('Recent coin transactions (1)'), findsOneWidget);
      expect(find.text('Admin balance adjustment'), findsOneWidget);
      expect(find.textContaining('by @pulseadmin'), findsOneWidget);
      expect(find.text('+50 coins'), findsOneWidget);
      expect(find.text('Recent diamond transactions (1)'), findsOneWidget);
      expect(find.text('Chat & call earnings'), findsOneWidget);
      expect(find.text('+500 diamonds'), findsOneWidget);
      expect(find.text('Withdrawals (1)'), findsOneWidget);
      expect(find.textContaining('WD-20261229-0001 \u2022 5,000 diamonds \u2192 \$1.00'), findsOneWidget);
      expect(find.text('Adjust coins'), findsOneWidget);
      expect(find.text('Make admin'), findsOneWidget);

      // Coin adjustment: local validation, then a real API call and refreshed balance.
      await tester.tap(find.byKey(const ValueKey('admin-user-adjust-coins')));
      await settle(tester);
      expect(find.text('Adjust coins'), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('admin-adjust-confirm')));
      await settle(tester);
      expect(find.text('Enter a non-zero whole number (negative to deduct).'), findsOneWidget);
      expect(api.adminAdjustments, isEmpty);

      await tester.enterText(find.byKey(const ValueKey('admin-adjust-amount')), '-9999');
      await tester.enterText(find.byKey(const ValueKey('admin-adjust-reason')), 'Too much');
      await tester.tap(find.byKey(const ValueKey('admin-adjust-confirm')));
      await settle(tester);
      expect(find.text('Insufficient coins balance (250 available).'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('admin-adjust-amount')), '150');
      await tester.enterText(find.byKey(const ValueKey('admin-adjust-reason')), '');
      await tester.tap(find.byKey(const ValueKey('admin-adjust-confirm')));
      await settle(tester);
      expect(find.text('A reason is required for manual adjustments.'), findsOneWidget);
      expect(api.adminAdjustments, isEmpty);

      await tester.enterText(find.byKey(const ValueKey('admin-adjust-reason')), 'Compensation for failed call');
      await tester.tap(find.byKey(const ValueKey('admin-adjust-confirm')));
      await settle(tester);
      expect(api.adminAdjustments, [
        {'userId': 'u_nova', 'currency': 'COINS', 'amount': 150, 'reason': 'Compensation for failed call'},
      ]);
      expect(find.text('coins adjusted for @nova: 250 \u2192 400.'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-adjust-confirm')), findsNothing);
      expect(find.text('400 coins'), findsOneWidget);
      await _closeSnackBars(tester);

      // Diamond deduction.
      await tester.tap(find.byKey(const ValueKey('admin-user-adjust-diamonds')));
      await settle(tester);
      expect(find.text('Adjust diamonds'), findsNWidgets(2));
      await tester.enterText(find.byKey(const ValueKey('admin-adjust-amount')), '-500');
      await tester.enterText(find.byKey(const ValueKey('admin-adjust-reason')), 'Duplicate credit correction');
      await tester.tap(find.byKey(const ValueKey('admin-adjust-confirm')));
      await settle(tester);
      expect(api.adminAdjustments.last, {
        'userId': 'u_nova',
        'currency': 'DIAMONDS',
        'amount': -500,
        'reason': 'Duplicate credit correction',
      });
      expect(find.text('diamonds adjusted for @nova: 6,500 \u2192 6,000.'), findsOneWidget);
      expect(find.text('6,000 diamonds'), findsOneWidget);
      await _closeSnackBars(tester);

      // Suspend with a required reason, then reactivate.
      await tester.tap(find.byKey(const ValueKey('admin-user-status')));
      await settle(tester);
      expect(find.text('Change account status'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('admin-status-confirm')));
      await settle(tester);
      expect(find.text('A reason is required to suspend or ban an account.'), findsOneWidget);
      expect(api.adminStatusUpdates, isEmpty);

      await tester.enterText(find.byKey(const ValueKey('admin-status-reason')), 'Chargeback fraud review');
      await tester.tap(find.byKey(const ValueKey('admin-status-confirm')));
      await settle(tester);
      expect(api.adminStatusUpdates, [
        {'userId': 'u_nova', 'status': 'SUSPENDED', 'reason': 'Chargeback fraud review'},
      ]);
      expect(find.text('Account status changed to SUSPENDED.'), findsOneWidget);
      expect(find.text('SUSPENDED'), findsWidgets);
      await _closeSnackBars(tester);

      await tester.tap(find.byKey(const ValueKey('admin-user-status')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('admin-status-confirm')));
      await settle(tester);
      expect(api.adminStatusUpdates.last, {'userId': 'u_nova', 'status': 'ACTIVE', 'reason': null});
      expect(find.text('Account status changed to ACTIVE.'), findsOneWidget);
      await _closeSnackBars(tester);

      // Promote to admin and back.
      await tester.tap(find.byKey(const ValueKey('admin-user-role')));
      await settle(tester);
      expect(find.text('Promote to admin?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('admin-role-confirm')));
      await settle(tester);
      expect(api.adminRoleUpdates, [
        {'userId': 'u_nova', 'role': 'ADMIN'},
      ]);
      expect(find.text('@nova is now admin.'), findsOneWidget);
      expect(find.text('Remove admin'), findsOneWidget);
      await _closeSnackBars(tester);

      await tester.tap(find.byKey(const ValueKey('admin-user-role')));
      await settle(tester);
      expect(find.text('Remove admin role?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('admin-role-confirm')));
      await settle(tester);
      expect(api.adminRoleUpdates.last, {'userId': 'u_nova', 'role': 'USER'});
      expect(find.text('@nova is now user.'), findsOneWidget);
      await _closeSnackBars(tester);

      // Closing the sheet reloads the users list.
      await tester.tap(find.byKey(const ValueKey('admin-user-sheet-close')));
      await settle(tester);
      expect(find.text('User management'), findsNothing);
      expect(api.adminUserQueries, hasLength(2));
      expect(find.text('400 coins'), findsOneWidget);
      expect(find.text('6,000 diamonds'), findsOneWidget);
    });

    testWidgets('shows user detail and adjustment errors honestly', (tester) async {
      final api = FakeEconomyApi()
        ..adminUserItems = [makeAdminUser()]
        ..adminUserDetailError = dioError(503, 'User lookup failed');
      await _openAdmin(tester, api);
      await _openTab(tester, 'Users');

      await tester.tap(find.byKey(const ValueKey('admin-user-manage-u_nova')));
      await settle(tester);
      expect(find.text('User lookup failed'), findsOneWidget);
      expect(api.adminUserDetailRequests, ['u_nova']);

      api.adminUserDetailError = null;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(find.text('User lookup failed'), findsNothing);
      expect(find.text('User management'), findsOneWidget);
      expect(find.textContaining('Verified \u2022 Passport \u2022 A12345678'), findsOneWidget);

      api.adminUserActionError = dioError(400, 'Insufficient coin balance');
      await tester.tap(find.byKey(const ValueKey('admin-user-adjust-coins')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('admin-adjust-amount')), '10');
      await tester.enterText(find.byKey(const ValueKey('admin-adjust-reason')), 'Correction');
      await tester.tap(find.byKey(const ValueKey('admin-adjust-confirm')));
      await settle(tester);
      expect(find.text('Insufficient coin balance'), findsOneWidget);
      // The dialog stays open with the server error so nothing is silently lost.
      expect(find.byKey(const ValueKey('admin-adjust-confirm')), findsOneWidget);
      expect(api.adminAdjustments, hasLength(1));

      await tester.tap(find.text('Cancel'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('admin-user-sheet-close')));
      await settle(tester);
      expect(find.text('User management'), findsNothing);
    });
  });

  group('Admin overview analytics and queues', () {
    testWidgets('renders analytics, moderation tiles, open queues and quick actions', (tester) async {
      final api = FakeEconomyApi()
        ..adminReportItems = [makeAdminReport(id: 'rep_overview')]
        ..overview = makeOverview(
          analytics: makeAnalytics(),
          moderation: const {'openReports': 2, 'openSupportTickets': 1, 'suspendedUsers': 1, 'bannedUsers': 0},
          openReports: [makeAdminReport(id: 'rep_overview')],
          openSupportTickets: [makeAdminTicket()],
        );
      await _openAdmin(tester, api);

      expect(find.text('Last 3 days'), findsOneWidget);
      expect(find.textContaining('rev \$16.96'), findsOneWidget);
      expect(find.text('rev \$16.96 \u2022 spend 500'), findsOneWidget);
      expect(find.text('Daily paid coin revenue (USD cents)'), findsOneWidget);
      expect(find.text('Daily coins spent on chats, calls & gifts'), findsOneWidget);
      expect(find.text('Reports filed'), findsOneWidget);
      expect(find.text('New women'), findsOneWidget);
      expect(find.text('Open reports'), findsOneWidget);
      expect(find.text('Open support tickets'), findsOneWidget);
      expect(find.text('moderation queue'), findsOneWidget);
      expect(find.text('suspended 1 \u2022 banned 0'), findsOneWidget);
      expect(find.text('Open reports (1)'), findsOneWidget);
      expect(find.text('Spam \u2022 reported @nova'), findsOneWidget);
      expect(find.textContaining('Posting spam links'), findsOneWidget);
      expect(find.text('Open support tickets (1)'), findsOneWidget);
      expect(find.text('App crashes on login'), findsOneWidget);
      expect(find.text('View audit log'), findsOneWidget);

      // Quick action opens the moderation queue with real data.
      await tester.tap(find.byKey(const ValueKey('admin-quick-reports')));
      await settle(tester);
      expect(api.adminReportRequests.last, {'status': 'OPEN', 'take': 50, 'skip': 0});
      expect(find.byKey(const ValueKey('admin-report-card-rep_overview')), findsOneWidget);

      await _openTab(tester, 'Overview');
      // The overview is rebuilt when returning from a distant tab and reloads.
      expect(api.overviewCalls, 2);

      // Quick action opens the audit tab.
      await tester.tap(find.byKey(const ValueKey('admin-quick-audit')));
      await settle(tester);
      expect(api.adminAuditRequests, isNotEmpty);
      expect(find.text('Admin audit log'), findsOneWidget);

      await _openTab(tester, 'Overview');
      // Open the broadcast composer from the overview.
      await tester.tap(find.byKey(const ValueKey('admin-quick-broadcast')));
      await settle(tester);
      expect(find.text('Send announcement'), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('admin-broadcast-send')));
      await settle(tester);
      expect(find.text('Title must be at least 2 characters.'), findsOneWidget);
      expect(api.adminBroadcasts, isEmpty);

      await tester.enterText(find.byKey(const ValueKey('admin-broadcast-title')), 'Maintenance tonight');
      await tester.enterText(find.byKey(const ValueKey('admin-broadcast-body')), 'Pulse restarts at 2 AM UTC.');
      await tester.tap(find.byKey(const ValueKey('admin-broadcast-audience-WOMEN')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('admin-broadcast-send')));
      await settle(tester);
      expect(api.adminBroadcasts, [
        {'title': 'Maintenance tonight', 'body': 'Pulse restarts at 2 AM UTC.', 'audience': 'WOMEN'},
      ]);
      expect(find.text('Announcement sent to 2 active users.'), findsOneWidget);
      // The overview reloads so its audit trail and counts stay current.
      expect(api.overviewCalls, 4);
      expect(find.text('Economy overview'), findsOneWidget);
    });

    testWidgets('surfaces broadcast failures without claiming success', (tester) async {
      final api = FakeEconomyApi()..adminBroadcastError = dioError(503, 'Notifications are unavailable');
      await _openAdmin(tester, api);
      await tester.tap(find.byKey(const ValueKey('admin-quick-broadcast')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('admin-broadcast-title')), 'Hello');
      await tester.tap(find.byKey(const ValueKey('admin-broadcast-send')));
      await settle(tester);

      expect(api.adminBroadcasts, hasLength(1));
      expect(find.text('Notifications are unavailable'), findsOneWidget);
      expect(find.textContaining('Announcement sent'), findsNothing);
      expect(find.byKey(const ValueKey('admin-broadcast-send')), findsOneWidget);
    });
  });

  group('Admin reports', () {
    testWidgets('lists reports with counts and resolves by dismiss, remove post and ban', (tester) async {
      final api = FakeEconomyApi()
        ..adminReportItems = [
          makeAdminReport(
            id: 'rep_1',
            reason: 'SPAM',
            details: 'Spammy link',
            postText: 'Buy followers cheap',
            reportedUsername: 'nova',
            reportedDisplayName: 'Nova Doe',
            reporterUsername: 'kai',
          ),
          makeAdminReport(
            id: 'rep_2',
            reason: 'HARASSMENT',
            details: 'Mean message',
            reportedUsername: 'kai',
            reportedDisplayName: 'Kai Mensah',
            reporterUsername: 'nova',
          ),
          makeAdminReport(id: 'rep_3', reason: 'OTHER', status: 'RESOLVED'),
        ];
      await _openAdmin(tester, api);
      await _openTab(tester, 'Reports');

      expect(api.adminReportRequests.last, {'status': 'OPEN', 'take': 50, 'skip': 0});
      expect(find.text('Open (2)'), findsOneWidget);
      expect(find.text('Resolved (1)'), findsOneWidget);
      expect(find.text('Dismissed (0)'), findsOneWidget);
      expect(find.text('All (3)'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-report-card-rep_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-report-card-rep_2')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-report-card-rep_3')), findsNothing);
      expect(find.text('Spam'), findsOneWidget);
      expect(find.text('Reported @nova (Nova Doe) \u2022 ACTIVE'), findsOneWidget);
      expect(find.textContaining('By @kai \u2022 '), findsOneWidget);
      expect(find.text('Post: "Buy followers cheap"'), findsOneWidget);
      expect(find.text('Reported @kai (Kai Mensah) \u2022 ACTIVE'), findsOneWidget);

      // Dismiss rep_2 with an optional note.
      await tester.tap(find.byKey(const ValueKey('admin-report-action-rep_2-DISMISS')));
      await settle(tester);
      expect(find.text('Dismiss report'), findsWidgets);
      await tester.enterText(find.byKey(const ValueKey('admin-report-note')), 'Not harassment');
      await tester.tap(find.byKey(const ValueKey('admin-report-confirm')));
      await settle(tester);
      expect(api.adminReportActions, [
        {'reportId': 'rep_2', 'action': 'DISMISS', 'note': 'Not harassment'},
      ]);
      expect(find.text('Report dismissed.'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-report-card-rep_2')), findsNothing);
      expect(find.text('Open (1)'), findsOneWidget);
      expect(find.text('Dismissed (1)'), findsOneWidget);
      await _closeSnackBars(tester);

      // Remove the reported post on rep_1.
      await tester.tap(find.byKey(const ValueKey('admin-report-action-rep_1-REMOVE_POST')));
      await settle(tester);
      expect(find.text('Remove post'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('admin-report-confirm')));
      await settle(tester);
      expect(api.adminReportActions.last, {'reportId': 'rep_1', 'action': 'REMOVE_POST', 'note': ''});
      expect(find.text('Post removed and report closed.'), findsOneWidget);
      expect(find.text('No OPEN reports.'), findsOneWidget);
      await _closeSnackBars(tester);

      // All filter shows resolved/dismissed reports with status badges.
      await tester.tap(find.byKey(const ValueKey('admin-report-filter-ALL')));
      await settle(tester);
      expect(api.adminReportRequests.last['status'], 'ALL');
      expect(find.byKey(const ValueKey('admin-report-card-rep_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-report-card-rep_2')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-report-card-rep_3')), findsOneWidget);
      expect(find.text('RESOLVED'), findsNWidgets(2));
      expect(find.text('DISMISSED'), findsOneWidget);
      // Resolved reports no longer offer moderation actions.
      expect(find.byKey(const ValueKey('admin-report-action-rep_1-BAN_USER')), findsNothing);

      // Server failure is shown honestly and refresh recovers.
      api.adminReportError = dioError(503, 'Moderation queue is down');
      await tester.tap(find.byKey(const ValueKey('admin-report-filter-DISMISSED')));
      await settle(tester);
      expect(find.text('Moderation queue is down'), findsOneWidget);
      api.adminReportError = null;
      await tester.tap(find.byKey(const ValueKey('admin-report-refresh')));
      await settle(tester);
      expect(find.text('Moderation queue is down'), findsNothing);
      expect(api.adminReportRequests.last['status'], 'DISMISSED');
      expect(find.byKey(const ValueKey('admin-report-card-rep_2')), findsOneWidget);
    });

    testWidgets('bans the reported user from an open report and reports empty state', (tester) async {
      final api = FakeEconomyApi()
        ..adminReportItems = [
          makeAdminReport(id: 'rep_ban', reason: 'IMPERSONATION', reportedUsername: 'fake', reportedDisplayName: 'Fake Nova'),
        ];
      await _openAdmin(tester, api);
      await _openTab(tester, 'Reports');

      expect(find.text('Reported @fake (Fake Nova) \u2022 ACTIVE'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-report-action-rep_ban-REMOVE_POST')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('admin-report-action-rep_ban-BAN_USER')));
      await settle(tester);
      expect(find.text('Ban user'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('admin-report-confirm')));
      await settle(tester);

      expect(api.adminReportActions.single, {'reportId': 'rep_ban', 'action': 'BAN_USER', 'note': ''});
      expect(find.text('User banned and report closed.'), findsOneWidget);
      expect(find.text('No OPEN reports.'), findsOneWidget);
      expect(api.adminReportItems.single['reportedUser']['status'], 'BANNED');
    });
  });

  group('Admin support inbox', () {
    testWidgets('moves tickets through progress, resolve and reopen', (tester) async {
      final api = FakeEconomyApi()
        ..adminSupportItems = [
          makeAdminTicket(id: 'ticket_1'),
          makeAdminTicket(id: 'ticket_2', status: 'CLOSED', subject: 'Old question'),
        ];
      await _openAdmin(tester, api);
      await _openTab(tester, 'Support');

      expect(api.adminSupportRequests.last, {'status': 'OPEN', 'take': 50, 'skip': 0});
      expect(find.text('Open (1)'), findsOneWidget);
      expect(find.text('In progress (0)'), findsOneWidget);
      expect(find.text('Resolved (0)'), findsOneWidget);
      expect(find.text('Closed (1)'), findsOneWidget);
      expect(find.text('Old question'), findsNothing);
      expect(find.byKey(const ValueKey('admin-ticket-card-ticket_1')), findsOneWidget);
      expect(find.text('App crashes on login'), findsOneWidget);
      expect(find.textContaining('TECHNICAL ISSUE \u2022 @nova'), findsOneWidget);
      expect(find.text('The app closes right after I enter my password.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('admin-ticket-status-ticket_1-IN_PROGRESS')));
      await settle(tester);
      expect(api.adminSupportActions, [
        {'ticketId': 'ticket_1', 'status': 'IN_PROGRESS'},
      ]);
      expect(find.text('Ticket marked in progress.'), findsOneWidget);
      expect(find.text('No OPEN support tickets.'), findsOneWidget);
      await _closeSnackBars(tester);

      await tester.tap(find.byKey(const ValueKey('admin-ticket-filter-IN_PROGRESS')));
      await settle(tester);
      expect(api.adminSupportRequests.last['status'], 'IN_PROGRESS');
      expect(find.byKey(const ValueKey('admin-ticket-card-ticket_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-ticket-status-ticket_1-CLOSED')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-ticket-status-ticket_1-RESOLVED')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('admin-ticket-status-ticket_1-RESOLVED')));
      await settle(tester);
      expect(find.text('Ticket marked resolved.'), findsOneWidget);
      expect(find.text('No IN_PROGRESS support tickets.'), findsOneWidget);
      await _closeSnackBars(tester);

      await tester.tap(find.byKey(const ValueKey('admin-ticket-filter-RESOLVED')));
      await settle(tester);
      expect(find.byKey(const ValueKey('admin-ticket-card-ticket_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-ticket-status-ticket_1-OPEN')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('admin-ticket-status-ticket_1-OPEN')));
      await settle(tester);
      expect(find.text('Ticket marked open.'), findsOneWidget);
      expect(api.adminSupportActions, [
        {'ticketId': 'ticket_1', 'status': 'IN_PROGRESS'},
        {'ticketId': 'ticket_1', 'status': 'RESOLVED'},
        {'ticketId': 'ticket_1', 'status': 'OPEN'},
      ]);
    });

    testWidgets('shows inbox errors honestly and refreshes', (tester) async {
      final api = FakeEconomyApi()..adminSupportError = dioError(503, 'Support inbox unavailable');
      await _openAdmin(tester, api);
      await _openTab(tester, 'Support');

      expect(find.text('Support inbox unavailable'), findsOneWidget);
      api.adminSupportError = null;
      await tester.tap(find.byKey(const ValueKey('admin-ticket-refresh')));
      await settle(tester);
      expect(find.text('Support inbox unavailable'), findsNothing);
      expect(find.text('No OPEN support tickets.'), findsOneWidget);
    });
  });

  group('Admin transactions', () {
    testWidgets('searches the coin ledger, switches to diamonds and browses coin purchases', (tester) async {
      final api = FakeEconomyApi()
        ..adminLedger = {
          'COINS': [
            makeAdminLedgerEntry(id: 'tx_1', type: 'CHAT_CHARGE', amount: -20, balanceAfter: 80, username: 'kai'),
            makeAdminLedgerEntry(
              id: 'tx_2',
              type: 'COIN_PURCHASE',
              amount: 1000,
              balanceAfter: 1000,
              username: 'nova',
              reference: 'PL-1',
              actorUsername: 'pulseadmin',
            ),
          ],
          'DIAMONDS': [
            makeAdminLedgerEntry(
              id: 'dtx_1',
              currency: 'DIAMONDS',
              type: 'ADJUSTMENT',
              amount: 200,
              balanceAfter: 6700,
              username: 'nova',
              description: 'Promo bonus',
            ),
          ],
        }
        ..adminPurchases = [makeAdminPurchase()];
      await _openAdmin(tester, api);
      await _openTab(tester, 'Transactions');

      expect(api.adminTransactionRequests.last, {
        'currency': 'COINS',
        'type': 'ALL',
        'q': '',
        'take': 30,
        'skip': 0,
      });
      expect(find.text('Showing 2 of 2 ledger entries'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-tx-row-tx_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-tx-row-tx_2')), findsOneWidget);
      expect(find.text('Chat charge \u2022 @kai'), findsOneWidget);
      expect(find.text('Coin purchase \u2022 @nova'), findsOneWidget);
      expect(find.text('Recorded by @pulseadmin'), findsOneWidget);
      expect(find.text('-20 coins'), findsOneWidget);
      expect(find.text('+1,000 coins'), findsOneWidget);
      expect(find.text('bal 80'), findsOneWidget);

      // User search is sent to the API and filters the list.
      await tester.enterText(find.byKey(const ValueKey('admin-tx-search')), 'nova');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(api.adminTransactionRequests.last['q'], 'nova');
      expect(find.byKey(const ValueKey('admin-tx-row-tx_1')), findsNothing);
      expect(find.byKey(const ValueKey('admin-tx-row-tx_2')), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('admin-tx-search')), '');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);

      // Diamonds ledger.
      await tester.tap(find.byKey(const ValueKey('admin-tx-currency-DIAMONDS')));
      await settle(tester);
      expect(api.adminTransactionRequests.last['currency'], 'DIAMONDS');
      expect(api.adminTransactionRequests.last['type'], 'ALL');
      expect(find.byKey(const ValueKey('admin-tx-row-dtx_1')), findsOneWidget);
      expect(find.text('Admin adjustment \u2022 @nova'), findsOneWidget);
      expect(find.text('+200 diamonds'), findsOneWidget);
      expect(find.text('Promo bonus'), findsOneWidget);

      // Coin purchases with provider, price and status filter.
      await tester.tap(find.byKey(const ValueKey('admin-tx-currency-PURCHASES')));
      await settle(tester);
      expect(api.adminPurchaseRequests.last, {'status': 'ALL', 'take': 30, 'skip': 0});
      expect(find.byKey(const ValueKey('admin-tx-purchase-purchase_1')), findsOneWidget);
      expect(find.text('Starter \u2022 @kai'), findsOneWidget);
      expect(find.textContaining('Web checkout (Stripe) \u2022 ref PL-20261229-0001'), findsOneWidget);
      expect(find.text('\$1.99'), findsOneWidget);
      expect(find.text('1,000 coins'), findsOneWidget);
      expect(find.text('PAID'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('admin-tx-type')));
      await settle(tester);
      await tester.tap(find.text('PAID').last);
      await settle(tester);
      expect(api.adminPurchaseRequests.last['status'], 'PAID');
    });

    testWidgets('shows ledger errors honestly and recovers on refresh', (tester) async {
      final api = FakeEconomyApi()
        ..adminLedger = {
          'COINS': [makeAdminLedgerEntry(id: 'tx_ok')],
          'DIAMONDS': [],
        }
        ..adminTransactionError = dioError(503, 'Ledger unavailable');
      await _openAdmin(tester, api);
      await _openTab(tester, 'Transactions');

      expect(find.text('Ledger unavailable'), findsOneWidget);
      api.adminTransactionError = null;
      await tester.tap(find.byKey(const ValueKey('admin-tx-refresh')));
      await settle(tester);
      expect(find.text('Ledger unavailable'), findsNothing);
      expect(find.byKey(const ValueKey('admin-tx-row-tx_ok')), findsOneWidget);
    });
  });

  group('Admin audit log', () {
    testWidgets('lists audit entries with admin, target and details and shows errors honestly', (tester) async {
      final api = FakeEconomyApi()
        ..adminAuditItems = [
          {
            'id': 'audit_1',
            'action': 'COINS_ADJUSTED',
            'targetType': 'User',
            'targetId': 'u_nova',
            'details': {
              'amount': 250,
              'reason': 'Compensation',
              'balanceBefore': 100,
              'balanceAfter': 350,
            },
            'createdAt': '2026-12-29T12:00:00.000Z',
            'admin': {'id': 'u_admin', 'username': 'pulseadmin', 'displayName': 'Pulse Admin'},
          },
          {
            'id': 'audit_2',
            'action': 'NOTIFICATION_BROADCAST',
            'targetType': 'Notification',
            'targetId': null,
            'details': {'audience': 'ALL', 'recipients': 12},
            'createdAt': '2026-12-28T09:00:00.000Z',
            'admin': {'id': 'u_admin', 'username': 'pulseadmin', 'displayName': 'Pulse Admin'},
          },
        ];
      await _openAdmin(tester, api);
      await _openTab(tester, 'Audit');

      expect(api.adminAuditRequests.last, {'take': 100});
      expect(find.text('Admin audit log'), findsOneWidget);
      expect(find.text('2 recorded actions (newest first)'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-audit-card-audit_1')), findsOneWidget);
      expect(find.text('Coins adjusted'), findsOneWidget);
      expect(find.text('By @pulseadmin \u2022 User u_nova'), findsOneWidget);
      expect(
        find.text('amount: 250 \u2022 reason: Compensation \u2022 balanceBefore: 100 \u2022 balanceAfter: 350'),
        findsOneWidget,
      );
      expect(find.text('Notification broadcast'), findsOneWidget);
      expect(find.text('By @pulseadmin \u2022 Notification'), findsOneWidget);
      expect(find.text('audience: ALL \u2022 recipients: 12'), findsOneWidget);

      api.adminAuditError = dioError(503, 'Audit trail unavailable');
      await tester.tap(find.byKey(const ValueKey('admin-audit-refresh')));
      await settle(tester);
      expect(find.text('Audit trail unavailable'), findsOneWidget);
      api.adminAuditError = null;
      await tester.tap(find.byKey(const ValueKey('admin-audit-refresh')));
      await settle(tester);
      expect(find.text('Audit trail unavailable'), findsNothing);
      expect(find.byKey(const ValueKey('admin-audit-card-audit_1')), findsOneWidget);
    });
  });
}
