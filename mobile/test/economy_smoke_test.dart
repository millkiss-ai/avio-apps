import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/screens/coin_balance_screen.dart';
import 'package:pulse/screens/diamond_transactions_screen.dart';
import 'package:pulse/screens/diamond_wallet_screen.dart';
import 'package:pulse/screens/kyc_screen.dart';
import 'package:pulse/screens/profile_screen.dart';
import 'package:pulse/screens/wallet_dashboard_screen.dart';
import 'package:pulse/screens/withdraw_screen.dart';

import 'economy_test_support.dart';

void main() {
  group('DiamondWalletScreen', () {
    testWidgets('woman sees live diamond balance, conversion, rules, activity and can cancel a pending withdrawal',
        (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..dashboard = makeDiamondDashboard(
          balance: 6500,
          pending: 500,
          lifetimeEarned: 7000,
          isWoman: true,
          kyc: makeKyc(status: 'VERIFIED'),
          withdrawals: [makeWithdrawal()],
          recentTransactions: [makeDiamondEntry()],
        );
      await tester.pumpWidget(wrapEconomy(api, const DiamondWalletScreen()));
      await settle(tester);

      expect(api.dashboardCalls, 1);
      expect(find.text('Diamonds & earnings'), findsOneWidget);
      expect(find.text('6,500 diamonds'), findsOneWidget);
      expect(find.text('\u2248 \$1.30 available value \u2022 500 pending payout'), findsOneWidget);
      expect(find.text('Lifetime earned'), findsOneWidget);
      expect(find.text('7,000'), findsOneWidget);
      expect(find.text('Cash out diamonds'), findsOneWidget);
      expect(find.text('Verified'), findsOneWidget);
      expect(find.text('5,000 diamonds = \$1.00 \u2022 minimum withdrawal 5,000 diamonds'), findsOneWidget);

      // Live rules card mirrors the admin settings returned by the API.
      expect(find.text('How Pulse coins and diamonds work'), findsOneWidget);
      expect(find.text('30 coins'), findsOneWidget);
      expect(find.text('250 coins / started minute'), findsOneWidget);
      expect(find.text('1,000 coins / started minute'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('Bank transfer (IBAN / account)'), findsOneWidget);
      expect(find.text('PayPal'), findsOneWidget);

      // Pending withdrawal request and recent ledger entry.
      expect(find.text('Withdrawal requests'), findsOneWidget);
      expect(find.textContaining('WD-20261229-0001'), findsOneWidget);
      expect(find.text('Pending review'), findsOneWidget);
      expect(find.text('Recent diamond activity'), findsOneWidget);
      expect(find.text('Chat & call earnings'), findsOneWidget);
      expect(find.text('+500'), findsOneWidget);

      final withdrawButton = tester.widget<FilledButton>(find.byKey(const ValueKey('diamond-withdraw-button')));
      expect(withdrawButton.onPressed, isNotNull);

      // Cancelling asks for confirmation before calling the API.
      await tester.tap(find.widgetWithText(TextButton, 'Cancel request'));
      await settle(tester);
      expect(find.text('Cancel withdrawal?'), findsOneWidget);
      expect(find.textContaining('5,000 diamonds will be returned'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel request'));
      await settle(tester);

      expect(api.cancelledWithdrawals, ['wd_1']);
      expect(find.text('Cancel withdrawal?'), findsNothing);
      expect(find.text('Withdrawal cancelled. Diamonds returned.'), findsOneWidget);
      expect(api.dashboardCalls, greaterThanOrEqualTo(2));
    });

    testWidgets('man sees read-only explanation and cannot request a withdrawal', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..dashboard = makeDiamondDashboard(isWoman: false, kyc: null, balance: 500, pending: 0);
      await tester.pumpWidget(wrapEconomy(api, const DiamondWalletScreen()));
      await settle(tester);

      expect(find.textContaining('women accounts only'), findsOneWidget);
      expect(find.text('Request withdrawal'), findsNothing);
      expect(find.byKey(const ValueKey('diamond-withdraw-button')), findsNothing);
      expect(find.byKey(const ValueKey('diamond-kyc-button')), findsNothing);
      expect(find.text('Cash out diamonds'), findsNothing);
      // Rules and recent activity are still visible for men.
      expect(find.text('How Pulse coins and diamonds work'), findsOneWidget);
      expect(find.text('Recent diamond activity'), findsOneWidget);
    });

    testWidgets('shows the real API error and retries', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()..dashboardError = dioError(503, 'Economy service is offline');
      await tester.pumpWidget(wrapEconomy(api, const DiamondWalletScreen()));
      await settle(tester);

      expect(find.text('Economy service is offline'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      api.dashboardError = null;
      api.dashboard = makeDiamondDashboard(balance: 7200, pending: 0, lifetimeEarned: 7200);
      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(api.dashboardCalls, 2);
      expect(find.text('7,200 diamonds'), findsOneWidget);
    });

    testWidgets('shows a cancel failure honestly without removing the request', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..dashboard = makeDiamondDashboard(kyc: makeKyc(status: 'VERIFIED'), withdrawals: [makeWithdrawal()])
        ..cancelError = dioError(409, 'Withdrawal is already approved and cannot be cancelled');
      await tester.pumpWidget(wrapEconomy(api, const DiamondWalletScreen()));
      await settle(tester);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel request'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel request'));
      await settle(tester);

      expect(api.cancelledWithdrawals, isEmpty);
      expect(find.text('Withdrawal is already approved and cannot be cancelled'), findsOneWidget);
      expect(find.textContaining('WD-20261229-0001'), findsOneWidget);
    });
  });

  group('DiamondTransactionsScreen', () {
    testWidgets('lists ledger entries and filters by real type', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..diamondTransactions = [
          makeDiamondEntry(id: 'd1', type: 'EARNING', amount: 500, description: 'Chat message earnings'),
          makeDiamondEntry(id: 'd2', type: 'GIFT_EARNING', amount: 250, description: 'Rose gift earnings'),
          makeDiamondEntry(id: 'd3', type: 'WITHDRAWAL', amount: -5000, description: 'Withdrawal WD-20261229-0001'),
        ];
      await tester.pumpWidget(wrapEconomy(api, const DiamondTransactionsScreen()));
      await settle(tester);

      expect(api.diamondTransactionRequests.last, {'type': 'ALL', 'take': 30, 'skip': 0});
      expect(find.text('Showing 3 of 3'), findsOneWidget);
      expect(find.text('Chat message earnings'), findsOneWidget);
      expect(find.text('Rose gift earnings'), findsOneWidget);
      expect(find.text('-5,000'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('diamond-filter-GIFT_EARNING')));
      await settle(tester);
      expect(api.diamondTransactionRequests.last['type'], 'GIFT_EARNING');
      expect(find.text('Rose gift earnings'), findsOneWidget);
      expect(find.text('Chat message earnings'), findsNothing);
      expect(find.text('Showing 1 of 1'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('diamond-filter-ADJUSTMENT')));
      await settle(tester);
      expect(find.text('No diamond transactions'), findsOneWidget);
      expect(find.textContaining('No adjustments diamond activity'), findsOneWidget);
    });

    testWidgets('loads more pages with skip and keeps earlier rows', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..diamondTransactions = [
          makeDiamondEntry(id: 'd1', amount: 100, description: 'First earning'),
          makeDiamondEntry(id: 'd2', amount: 200, description: 'Second earning'),
          makeDiamondEntry(id: 'd3', amount: 300, description: 'Third earning'),
        ]
        ..diamondPageSize = 2;
      await tester.pumpWidget(wrapEconomy(api, const DiamondTransactionsScreen()));
      await settle(tester);

      expect(find.text('Showing 2 of 3'), findsOneWidget);
      expect(find.text('First earning'), findsOneWidget);
      expect(find.text('Third earning'), findsNothing);
      final loadMore = find.byKey(const ValueKey('diamond-transactions-load-more'));
      expect(loadMore, findsOneWidget);

      await tester.ensureVisible(loadMore);
      await tester.tap(loadMore);
      await settle(tester);

      expect(api.diamondTransactionRequests, [
        {'type': 'ALL', 'take': 30, 'skip': 0},
        {'type': 'ALL', 'take': 30, 'skip': 2},
      ]);
      expect(find.text('Showing 3 of 3'), findsOneWidget);
      expect(find.text('First earning'), findsOneWidget);
      expect(find.text('Third earning'), findsOneWidget);
      expect(find.byKey(const ValueKey('diamond-transactions-load-more')), findsNothing);
    });

    testWidgets('shows an honest error and retries', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()..diamondTransactionsError = dioError(500, 'Ledger unavailable');
      await tester.pumpWidget(wrapEconomy(api, const DiamondTransactionsScreen()));
      await settle(tester);

      expect(find.text('Ledger unavailable'), findsOneWidget);
      api.diamondTransactionsError = null;
      api.diamondTransactions = [makeDiamondEntry(description: 'Chat message earnings')];
      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(find.text('Chat message earnings'), findsOneWidget);
    });
  });

  group('KycScreen', () {
    testWidgets('validates required fields before submitting', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi();
      await tester.pumpWidget(wrapEconomy(api, const KycScreen()));
      await settle(tester);

      expect(find.text('Not submitted'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('kyc-submit')));
      await settle(tester);

      expect(find.text('Enter your full legal name'), findsOneWidget);
      expect(find.text('Enter a valid ID number'), findsOneWidget);
      expect(api.submitKycCalls, 0);
    });

    testWidgets('submits real KYC details and returns success to the caller', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi();
      final results = <dynamic>[];
      await openTestScreen(tester, api, results, () => const KycScreen());
      await settle(tester);

      await tester.enterText(find.byKey(const ValueKey('kyc-legal-name')), 'Nova Doe');
      await tester.enterText(find.byKey(const ValueKey('kyc-id-number')), 'A12345678');
      await tester.enterText(find.byKey(const ValueKey('kyc-country')), 'NG');
      await tester.enterText(find.byKey(const ValueKey('kyc-phone')), '+2348000000000');
      await tester.tap(find.byKey(const ValueKey('kyc-submit')));
      await settle(tester);

      expect(api.submitKycCalls, 1);
      expect(api.lastKycPayload, {
        'legalName': 'Nova Doe',
        'idType': 'PASSPORT',
        'idNumber': 'A12345678',
        'country': 'NG',
        'phone': '+2348000000000',
      });
      expect(results, [true]);
      expect(api.kyc?['status'], 'PENDING');
    });

    testWidgets('shows submission errors honestly and stays on the form', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()..submitKycError = dioError(400, 'Enter a valid ID number (4-60 characters)');
      final results = <dynamic>[];
      await openTestScreen(tester, api, results, () => const KycScreen());
      await settle(tester);

      await tester.enterText(find.byKey(const ValueKey('kyc-legal-name')), 'Nova Doe');
      await tester.enterText(find.byKey(const ValueKey('kyc-id-number')), 'A12345678');
      await tester.tap(find.byKey(const ValueKey('kyc-submit')));
      await settle(tester);

      expect(find.text('Enter a valid ID number (4-60 characters)'), findsOneWidget);
      expect(results, isEmpty);
      expect(find.text('Submit your identity'), findsOneWidget);
    });

    testWidgets('verified status shows approval and rejected status shows reviewer note with resubmit form',
        (tester) async {
      useLargeSurface(tester);
      final verifiedApi = FakeEconomyApi()..kyc = makeKyc(status: 'VERIFIED', legalName: 'Nova Doe');
      await tester.pumpWidget(wrapEconomy(verifiedApi, const KycScreen()));
      await settle(tester);
      expect(find.text('Your identity is verified'), findsOneWidget);
      expect(find.byKey(const ValueKey('kyc-submit')), findsNothing);

      final rejectedApi = FakeEconomyApi()
        ..kyc = makeKyc(status: 'REJECTED', note: 'Document photo was blurry', legalName: 'Nova Doe', idType: 'NATIONAL_ID');
      await tester.pumpWidget(wrapEconomy(rejectedApi, const KycScreen(key: ValueKey('kyc-rejected'))));
      await settle(tester);
      expect(find.text('Rejected'), findsOneWidget);
      expect(find.text('Reviewer note: Document photo was blurry'), findsOneWidget);
      expect(find.text('Resubmit for review'), findsOneWidget);
      expect(tester.widget<TextFormField>(find.byKey(const ValueKey('kyc-legal-name'))).controller?.text, 'Nova Doe');
    });
  });

  group('WithdrawScreen', () {
    testWidgets('blocks withdrawal until identity is verified', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi();
      final dashboard = makeDiamondDashboard(kyc: null);
      await tester.pumpWidget(wrapEconomy(api, WithdrawScreen(dashboard: dashboard)));
      await settle(tester);

      expect(find.text('Identity verification: Not submitted'), findsOneWidget);
      expect(find.byKey(const ValueKey('withdraw-verify-identity')), findsOneWidget);
      expect(find.byKey(const ValueKey('withdraw-submit')), findsNothing);
    });

    testWidgets('pending identity cannot be bypassed', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi();
      final dashboard = makeDiamondDashboard(kyc: makeKyc(status: 'PENDING'));
      await tester.pumpWidget(wrapEconomy(api, WithdrawScreen(dashboard: dashboard)));
      await settle(tester);

      expect(find.text('Identity verification: Under review'), findsOneWidget);
      expect(find.textContaining('Your identity is being reviewed'), findsOneWidget);
      expect(find.byKey(const ValueKey('withdraw-verify-identity')), findsNothing);
      expect(find.byKey(const ValueKey('withdraw-submit')), findsNothing);
    });

    testWidgets('shows the server rate/fee preview, reuses the idempotency key on retry and submits', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()..submitWithdrawalError = dioError(503, 'Payout service is busy');
      final dashboard = makeDiamondDashboard(
        balance: 6500,
        kyc: makeKyc(status: 'VERIFIED', legalName: 'Nova Doe'),
        withdrawalFeeBps: 250,
      );
      final results = <dynamic>[];
      await openTestScreen(tester, api, results, () => WithdrawScreen(dashboard: dashboard));
      await settle(tester);

      expect(find.text('6,500 diamonds available'), findsOneWidget);
      expect(find.text('Minimum 5,000 diamonds \u2022 5,000 diamonds = \$1.00 \u2022 fee 2.50%'), findsOneWidget);
      expect(find.text('Requested'), findsOneWidget);
      expect(find.text('5,000 diamonds'), findsOneWidget);
      expect(find.text('Fee (2.50%)'), findsOneWidget);
      expect(find.text('-125 diamonds'), findsOneWidget);
      expect(find.text('4,875'), findsOneWidget);
      expect(find.text('You receive'), findsOneWidget);
      expect(find.text('\$0.97'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('withdraw-account-number')), '0123456789');
      await tester.enterText(find.byKey(const ValueKey('withdraw-bank-name')), 'Access Bank');
      await tester.ensureVisible(find.byKey(const ValueKey('withdraw-submit')));
      await tester.tap(find.byKey(const ValueKey('withdraw-submit')));
      await settle(tester);

      expect(api.withdrawalSubmissions, hasLength(1));
      expect(find.text('Payout service is busy'), findsOneWidget);
      expect(results, isEmpty);

      api.submitWithdrawalError = null;
      await tester.ensureVisible(find.byKey(const ValueKey('withdraw-submit')));
      await tester.tap(find.byKey(const ValueKey('withdraw-submit')));
      await settle(tester);

      expect(api.withdrawalSubmissions, hasLength(2));
      final first = api.withdrawalSubmissions[0];
      final second = api.withdrawalSubmissions[1];
      expect(second['idempotencyKey'], first['idempotencyKey']);
      expect((first['idempotencyKey'] as String).length, greaterThanOrEqualTo(8));
      expect(second['method'], 'bank_transfer');
      expect(second['accountName'], 'Nova Doe');
      expect(second['accountNumber'], '0123456789');
      expect(second['diamonds'], 5000);
      expect(second['bankName'], 'Access Bank');
      expect(results, [true]);
    });

    testWidgets('validates the amount locally against minimum and available balance', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi();
      final dashboard = makeDiamondDashboard(balance: 6500, kyc: makeKyc(status: 'VERIFIED'));
      await tester.pumpWidget(wrapEconomy(api, WithdrawScreen(dashboard: dashboard)));
      await settle(tester);

      await tester.enterText(find.byKey(const ValueKey('withdraw-diamonds')), '4000');
      await tester.tap(find.byKey(const ValueKey('withdraw-submit')));
      await settle(tester);
      expect(find.text('Minimum withdrawal is 5,000 diamonds'), findsOneWidget);
      expect(api.withdrawalSubmissions, isEmpty);

      await tester.enterText(find.byKey(const ValueKey('withdraw-diamonds')), '9000');
      await tester.tap(find.byKey(const ValueKey('withdraw-submit')));
      await settle(tester);
      expect(find.text('You only have 6,500 diamonds available'), findsOneWidget);
      expect(api.withdrawalSubmissions, isEmpty);
    });
  });

  group('Wallet dashboard diamond card', () {
    testWidgets('shows real diamond balance and opens the diamond wallet', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..walletBalance = 100
        ..dashboard = makeDiamondDashboard(balance: 6500, pending: 500, isWoman: true, kyc: makeKyc(status: 'VERIFIED'));
      await tester.pumpWidget(wrapEconomy(api, const WalletDashboardScreen()));
      await settle(tester);

      expect(find.text('Coins & wallet'), findsOneWidget);
      expect(find.text('100 coins'), findsOneWidget);
      expect(find.text('Diamond wallet'), findsOneWidget);
      expect(find.text('6,500 diamonds'), findsOneWidget);
      expect(find.textContaining('\$1.30 cash-out value'), findsOneWidget);
      expect(find.textContaining('500 pending'), findsOneWidget);
      expect(find.text('Diamonds, KYC & withdrawals'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('wallet-diamond-wallet')));
      await settle(tester);

      expect(find.text('Diamonds & earnings'), findsOneWidget);
      expect(api.dashboardCalls, greaterThanOrEqualTo(2));
    });

    testWidgets('coin wallet still works and offers retry when diamond balance fails', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..walletBalance = 250
        ..dashboardError = dioError(503, 'Diamond wallet is unavailable');
      await tester.pumpWidget(wrapEconomy(api, const WalletDashboardScreen()));
      await settle(tester);

      expect(find.text('250 coins'), findsOneWidget);
      expect(find.text('Diamond wallet is unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      api.dashboardError = null;
      api.dashboard = makeDiamondDashboard(balance: 6500, isWoman: true);
      await tester.tap(find.text('Retry'));
      await settle(tester);

      expect(find.text('Diamond wallet'), findsOneWidget);
      expect(find.text('6,500 diamonds'), findsOneWidget);
    });
  });

  group('Profile entries', () {
    testWidgets('regular user sees diamonds entry but no admin dashboard entry', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()..currentUser = {'role': 'USER', 'username': 'nova'};
      await tester.pumpWidget(wrapEconomy(api, const ProfileScreen()));
      await settle(tester);

      expect(find.byKey(const ValueKey('profile-diamond-wallet')), findsOneWidget);
      expect(find.text('Diamonds & earnings'), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-admin-dashboard')), findsNothing);
    });

    testWidgets('admin sees economy admin entry and it opens the overview', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..currentUser = {'role': 'ADMIN', 'username': 'pulseadmin'}
        ..overview = makeOverview(
          pendingWithdrawals: [makeAdminWithdrawal()],
          pendingKyc: [makeAdminKyc()],
        );
      await tester.pumpWidget(wrapEconomy(api, const ProfileScreen()));
      await settle(tester);

      final entry = find.byKey(const ValueKey('profile-admin-dashboard'));
      expect(entry, findsOneWidget);
      expect(find.text('Economy admin dashboard'), findsOneWidget);

      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await settle(tester);

      expect(find.text('Economy admin'), findsOneWidget);
      expect(find.text('Economy overview'), findsOneWidget);
      expect(api.overviewCalls, 1);
    });

    testWidgets('man profile shows only Coins and it opens the remaining coin balance only', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..currentUser = {'role': 'USER', 'username': 'kai'}
        ..walletBalance = 100
        ..profile = {
          'id': 'u_kai',
          'username': 'kai',
          'displayName': 'Kai',
          'gender': 'Man',
          'isVerified': false,
          'rankTier': 'Bronze',
          'rank': 1,
          'followers': 0,
          'following': 0,
          'profileViews': 0,
          'gallery': <dynamic>[],
          'interests': <dynamic>[],
          'relationshipStatusVisible': true,
          'relationshipIntentVisible': true,
          'galleryVisibility': 'public',
        };
      await tester.pumpWidget(wrapEconomy(api, const ProfileScreen()));
      await settle(tester);

      final coinsEntry = find.byKey(const ValueKey('profile-coins'));
      expect(coinsEntry, findsOneWidget);
      expect(find.text('Coins'), findsOneWidget);
      expect(find.text('Coins & wallet'), findsNothing);
      expect(find.byKey(const ValueKey('profile-diamond-wallet')), findsNothing);
      expect(find.text('Diamonds & earnings'), findsNothing);
      expect(find.byKey(const ValueKey('profile-admin-dashboard')), findsNothing);

      await tester.ensureVisible(coinsEntry);
      await tester.tap(coinsEntry);
      await settle(tester);

      expect(find.text('Coins'), findsOneWidget);
      expect(find.byKey(const ValueKey('coin-balance-card')), findsOneWidget);
      expect(find.text('Coin balance'), findsOneWidget);
      expect(find.text('100 coins'), findsOneWidget);
      expect(find.textContaining('Diamond'), findsNothing);
      expect(find.textContaining('diamond'), findsNothing);
      expect(find.text('Buy coins'), findsNothing);
      expect(find.text('Transactions'), findsNothing);
      expect(find.text('Rewards'), findsNothing);
      expect(api.walletDashboardCalls, 1);
      expect(api.dashboardCalls, 0);
    });

    testWidgets('woman profile keeps Coins & wallet and Diamonds & earnings untouched', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..currentUser = {'role': 'USER', 'username': 'nova'}
        ..profile = {
          'id': 'u_nova',
          'username': 'nova',
          'displayName': 'Nova',
          'gender': 'Woman',
          'isVerified': false,
          'rankTier': 'Bronze',
          'rank': 1,
          'followers': 0,
          'following': 0,
          'profileViews': 0,
          'gallery': <dynamic>[],
          'interests': <dynamic>[],
          'relationshipStatusVisible': true,
          'relationshipIntentVisible': true,
          'galleryVisibility': 'public',
        };
      await tester.pumpWidget(wrapEconomy(api, const ProfileScreen()));
      await settle(tester);

      expect(find.byKey(const ValueKey('profile-coins')), findsNothing);
      expect(find.text('Coins & wallet'), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-diamond-wallet')), findsOneWidget);
      expect(find.text('Diamonds & earnings'), findsOneWidget);

      await tester.tap(find.text('Coins & wallet'));
      await settle(tester);
      expect(find.text('Coins & wallet'), findsOneWidget);
      expect(find.text('Diamond wallet'), findsOneWidget);
    });

    testWidgets('coin balance screen shows failures honestly and retries', (tester) async {
      useLargeSurface(tester);
      final api = FakeEconomyApi()
        ..walletBalance = 100
        ..walletDashboardError = dioError(503, 'Coin balance is unavailable');
      await tester.pumpWidget(wrapEconomy(api, const CoinBalanceScreen()));
      await settle(tester);

      expect(find.text('Coin balance is unavailable'), findsOneWidget);
      expect(find.text('100 coins'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);

      api.walletDashboardError = null;
      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(find.text('Coin balance is unavailable'), findsNothing);
      expect(find.text('100 coins'), findsOneWidget);
      expect(find.textContaining('Diamond'), findsNothing);
      expect(api.walletDashboardCalls, 2);
    });
  });
}
