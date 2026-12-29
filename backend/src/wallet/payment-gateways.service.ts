import {
  BadGatewayException,
  BadRequestException,
  Injectable,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import {
  createHmac,
  createPrivateKey,
  createSign,
  KeyObject,
  timingSafeEqual,
} from 'crypto';
import {
  CoinPackage,
  LAUNCH_COUNTRIES,
  PAYMENT_METHODS,
  PAYMENT_METHODS_NOTE,
  PaymentProviderId,
} from './wallet.constants';

export type StripeCheckoutSession = { id: string; url: string };
export type StripeEvent = {
  id?: string;
  type: string;
  data: { object: Record<string, any> };
};

export type ProviderStatus = {
  configured: boolean;
  reason: string | null;
  setupHint: string | null;
};

type GoogleConfig = { packageName: string; clientEmail: string; privateKey: string };
type AppleConfig = {
  bundleId: string;
  issuerId: string;
  keyId: string;
  key: KeyObject;
  environment: 'Production' | 'Sandbox';
  baseUrl: string;
};

function envValue(name: string): string {
  const value = process.env[name];
  return typeof value === 'string' ? value.trim() : '';
}

function base64UrlJson(value: unknown): string {
  return Buffer.from(JSON.stringify(value), 'utf8').toString('base64url');
}

function decodeJwtPayload(token: string): Record<string, any> {
  const parts = token.split('.');
  if (parts.length !== 3) throw new Error('Malformed token');
  const json = Buffer.from(parts[1], 'base64url').toString('utf8');
  const payload = JSON.parse(json);
  if (!payload || typeof payload !== 'object') throw new Error('Malformed token payload');
  return payload as Record<string, any>;
}

/**
 * Real payment-provider integrations for Module 10 (Page 42):
 * - Stripe Checkout + signed webhooks for web card/wallet purchases
 * - Google Play Developer API verification + consumption for Android
 * - App Store Server API transaction lookup for iOS
 *
 * No provider is faked: if credentials are missing the provider is reported as
 * unconfigured and purchase attempts fail with a real 503 error.
 */
@Injectable()
export class PaymentGatewaysService {
  // ---------------------------------------------------------------------------
  // Configuration & status
  // ---------------------------------------------------------------------------

  private stripeMissing(): string[] {
    const missing: string[] = [];
    if (!envValue('STRIPE_SECRET_KEY')) missing.push('STRIPE_SECRET_KEY');
    if (!envValue('STRIPE_WEBHOOK_SECRET')) missing.push('STRIPE_WEBHOOK_SECRET');
    return missing;
  }

  private googleConfig(): { config: GoogleConfig | null; missing: string[]; invalid: string | null } {
    const missing: string[] = [];
    const packageName = envValue('GOOGLE_PLAY_PACKAGE_NAME');
    const raw = envValue('GOOGLE_PLAY_SERVICE_ACCOUNT_JSON');
    if (!packageName) missing.push('GOOGLE_PLAY_PACKAGE_NAME');
    if (!raw) missing.push('GOOGLE_PLAY_SERVICE_ACCOUNT_JSON');
    if (missing.length) return { config: null, missing, invalid: null };

    let parsed: any;
    try {
      const jsonText = raw.startsWith('{') ? raw : Buffer.from(raw, 'base64').toString('utf8');
      parsed = JSON.parse(jsonText);
    } catch {
      return {
        config: null,
        missing: [],
        invalid: 'GOOGLE_PLAY_SERVICE_ACCOUNT_JSON is not valid JSON.',
      };
    }
    if (
      !parsed ||
      typeof parsed.client_email !== 'string' ||
      !parsed.client_email.includes('@') ||
      typeof parsed.private_key !== 'string' ||
      !parsed.private_key.includes('PRIVATE KEY')
    ) {
      return {
        config: null,
        missing: [],
        invalid:
          'GOOGLE_PLAY_SERVICE_ACCOUNT_JSON must be a Google service-account key containing client_email and private_key.',
      };
    }
    return {
      config: {
        packageName,
        clientEmail: parsed.client_email,
        privateKey: parsed.private_key.replace(/\\n/g, '\n'),
      },
      missing: [],
      invalid: null,
    };
  }

  private appleConfig(): { config: AppleConfig | null; missing: string[]; invalid: string | null } {
    const missing: string[] = [];
    const bundleId = envValue('APPLE_BUNDLE_ID');
    const issuerId = envValue('APPLE_ISSUER_ID');
    const keyId = envValue('APPLE_KEY_ID');
    const rawKey = process.env.APPLE_PRIVATE_KEY?.trim() ?? '';
    if (!bundleId) missing.push('APPLE_BUNDLE_ID');
    if (!issuerId) missing.push('APPLE_ISSUER_ID');
    if (!keyId) missing.push('APPLE_KEY_ID');
    if (!rawKey) missing.push('APPLE_PRIVATE_KEY');
    if (missing.length) return { config: null, missing, invalid: null };

    const pem = rawKey.replace(/\\n/g, '\n');
    let key: KeyObject;
    try {
      key = createPrivateKey(pem);
    } catch {
      return {
        config: null,
        missing: [],
        invalid: 'APPLE_PRIVATE_KEY is not a valid PEM-encoded private key (use the .p8 key from App Store Connect).',
      };
    }
    const environment = envValue('APPLE_IAP_ENVIRONMENT').toLowerCase() === 'sandbox' ? 'Sandbox' : 'Production';
    return {
      config: {
        bundleId,
        issuerId,
        keyId,
        key,
        environment,
        baseUrl:
          environment === 'Sandbox'
            ? 'https://api.storekit-sandbox.itunes.apple.com'
            : 'https://api.storekit.itunes.apple.com',
      },
      missing: [],
      invalid: null,
    };
  }

  providerStatus(provider: PaymentProviderId): ProviderStatus {
    if (provider === 'WEB_GATEWAY') {
      const missing = this.stripeMissing();
      if (missing.length) {
        return {
          configured: false,
          reason: 'Card & wallet checkout is not configured on this server.',
          setupHint: `Set ${missing.join(', ')} in backend/.env and restart the API.`,
        };
      }
      return { configured: true, reason: null, setupHint: null };
    }
    if (provider === 'GOOGLE_PLAY') {
      const status = this.googleConfig();
      if (status.config) return { configured: true, reason: null, setupHint: null };
      return {
        configured: false,
        reason: status.invalid
          ? 'Google Play Billing credentials on this server are invalid.'
          : 'Google Play Billing is not configured on this server.',
        setupHint: status.invalid ?? `Set ${status.missing.join(', ')} in backend/.env and restart the API.`,
      };
    }
    const status = this.appleConfig();
    if (status.config) return { configured: true, reason: null, setupHint: null };
    return {
      configured: false,
      reason: status.invalid
        ? 'Apple In-App Purchase credentials on this server are invalid.'
        : 'Apple In-App Purchase is not configured on this server.',
      setupHint: status.invalid ?? `Set ${status.missing.join(', ')} in backend/.env and restart the API.`,
    };
  }

  assertStripeReady() {
    const missing = this.stripeMissing();
    if (missing.length) {
      throw new ServiceUnavailableException(
        `Card & wallet checkout is not configured. Set ${missing.join(', ')} in backend/.env and restart the API.`,
      );
    }
  }

  assertGooglePlayReady() {
    const status = this.googleConfig();
    if (status.config) return;
    throw new ServiceUnavailableException(
      status.invalid ??
        `Google Play Billing is not configured. Set ${status.missing.join(', ')} in backend/.env and restart the API.`,
    );
  }

  assertAppleReady() {
    const status = this.appleConfig();
    if (status.config) return;
    throw new ServiceUnavailableException(
      status.invalid ??
        `Apple In-App Purchase is not configured. Set ${status.missing.join(', ')} in backend/.env and restart the API.`,
    );
  }

  paymentMethods() {
    return {
      methods: PAYMENT_METHODS.map((method) => {
        const status = this.providerStatus(method.provider);
        return {
          ...method,
          configured: status.configured,
          status: status.configured ? 'ready' : 'not_configured',
          reason: status.reason,
          setupHint: status.setupHint,
        };
      }),
      launchCountries: LAUNCH_COUNTRIES,
      note: PAYMENT_METHODS_NOTE,
    };
  }

  // ---------------------------------------------------------------------------
  // Stripe Checkout (web purchases)
  // ---------------------------------------------------------------------------

  async createStripeCheckoutSession(
    purchase: {
      id: string;
      reference: string;
      packageName: string;
      totalCoins: number;
      coins: number;
      bonusCoins: number;
      priceCents: number;
      currency: string;
    },
    urls: { successUrl: string; cancelUrl: string },
  ): Promise<StripeCheckoutSession> {
    this.assertStripeReady();
    const secretKey = envValue('STRIPE_SECRET_KEY');
    const coinLabel = `${purchase.totalCoins.toLocaleString('en-US')} coins`;
    const breakdown =
      purchase.bonusCoins > 0
        ? `${purchase.coins.toLocaleString('en-US')} coins + ${purchase.bonusCoins.toLocaleString('en-US')} bonus coins`
        : `${purchase.coins.toLocaleString('en-US')} coins`;
    const params = new URLSearchParams();
    params.set('mode', 'payment');
    params.set('success_url', urls.successUrl);
    params.set('cancel_url', urls.cancelUrl);
    params.set('client_reference_id', purchase.reference);
    params.set('line_items[0][quantity]', '1');
    params.set('line_items[0][price_data][currency]', purchase.currency.toLowerCase());
    params.set('line_items[0][price_data][unit_amount]', String(purchase.priceCents));
    params.set('line_items[0][price_data][product_data][name]', `Pulse ${purchase.packageName} - ${coinLabel}`);
    params.set('line_items[0][price_data][product_data][description]', breakdown);
    params.set('metadata[purchaseId]', purchase.id);
    params.set('metadata[reference]', purchase.reference);
    params.set('payment_intent_data[metadata][purchaseId]', purchase.id);
    params.set('payment_intent_data[metadata][reference]', purchase.reference);

    let response: Response;
    try {
      response = await fetch('https://api.stripe.com/v1/checkout/sessions', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${secretKey}`,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: params.toString(),
      });
    } catch (error: any) {
      throw new BadGatewayException(
        `Could not reach Stripe Checkout: ${error?.message ?? 'network error'}`,
      );
    }
    const data: any = await response.json().catch(() => null);
    if (!response.ok) {
      const detail =
        typeof data?.error?.message === 'string' && data.error.message.trim()
          ? data.error.message.trim()
          : `Stripe returned HTTP ${response.status}`;
      throw new BadGatewayException(`Stripe Checkout could not be started: ${detail}`);
    }
    if (!data || typeof data.id !== 'string' || typeof data.url !== 'string' || !data.url) {
      throw new BadGatewayException('Stripe Checkout returned an unexpected response.');
    }
    return { id: data.id, url: data.url };
  }

  // ---------------------------------------------------------------------------
  // Stripe Checkout (web subscriptions, Module 11 VIP Membership)
  // ---------------------------------------------------------------------------

  async createStripeSubscriptionCheckoutSession(
    payment: {
      id: string;
      reference: string;
      planId: string;
      planName: string;
      priceCents: number;
      currency: string;
    },
    urls: { successUrl: string; cancelUrl: string },
  ): Promise<StripeCheckoutSession> {
    this.assertStripeReady();
    const secretKey = envValue('STRIPE_SECRET_KEY');
    const params = new URLSearchParams();
    params.set('mode', 'subscription');
    params.set('success_url', urls.successUrl);
    params.set('cancel_url', urls.cancelUrl);
    params.set('client_reference_id', payment.reference);
    params.set('line_items[0][quantity]', '1');
    params.set('line_items[0][price_data][currency]', payment.currency.toLowerCase());
    params.set('line_items[0][price_data][unit_amount]', String(payment.priceCents));
    params.set('line_items[0][price_data][recurring][interval]', 'month');
    params.set('line_items[0][price_data][product_data][name]', `Pulse VIP ${payment.planName}`);
    params.set(
      'line_items[0][price_data][product_data][description]',
      `${payment.planName} VIP membership ΓÇö monthly subscription`,
    );
    params.set('metadata[vipPaymentId]', payment.id);
    params.set('metadata[reference]', payment.reference);
    params.set('metadata[planId]', payment.planId);
    params.set('metadata[kind]', 'vip');
    params.set('subscription_data[metadata][vipPaymentId]', payment.id);
    params.set('subscription_data[metadata][reference]', payment.reference);
    params.set('subscription_data[metadata][planId]', payment.planId);
    params.set('subscription_data[metadata][kind]', 'vip');

    let response: Response;
    try {
      response = await fetch('https://api.stripe.com/v1/checkout/sessions', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${secretKey}`,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: params.toString(),
      });
    } catch (error: any) {
      throw new BadGatewayException(
        `Could not reach Stripe Checkout: ${error?.message ?? 'network error'}`,
      );
    }
    const data: any = await response.json().catch(() => null);
    if (!response.ok) {
      const detail =
        typeof data?.error?.message === 'string' && data.error.message.trim()
          ? data.error.message.trim()
          : `Stripe returned HTTP ${response.status}`;
      throw new BadGatewayException(`Stripe Checkout could not be started: ${detail}`);
    }
    if (!data || typeof data.id !== 'string' || typeof data.url !== 'string' || !data.url) {
      throw new BadGatewayException('Stripe Checkout returned an unexpected response.');
    }
    return { id: data.id, url: data.url };
  }

  /** Marks an existing Stripe subscription to stop renewing at period end. */
  async setStripeSubscriptionCancelAtPeriodEnd(
    subscriptionId: string,
  ): Promise<{ id: string; cancelAtPeriodEnd: boolean }> {
    this.assertStripeReady();
    const secretKey = envValue('STRIPE_SECRET_KEY');
    const id = subscriptionId.trim();
    if (!id) throw new BadRequestException('Stripe subscription id is required');
    let response: Response;
    try {
      response = await fetch(`https://api.stripe.com/v1/subscriptions/${encodeURIComponent(id)}`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${secretKey}`,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: new URLSearchParams({ cancel_at_period_end: 'true' }).toString(),
      });
    } catch (error: any) {
      throw new BadGatewayException(
        `Could not reach Stripe to cancel the membership: ${error?.message ?? 'network error'}`,
      );
    }
    const data: any = await response.json().catch(() => null);
    if (!response.ok) {
      const detail =
        typeof data?.error?.message === 'string' && data.error.message.trim()
          ? data.error.message.trim()
          : `Stripe returned HTTP ${response.status}`;
      throw new BadGatewayException(`Stripe could not cancel the membership: ${detail}`);
    }
    return { id, cancelAtPeriodEnd: true };
  }

  /** Cancels an existing Stripe subscription immediately (used after an upgrade). */
  async cancelStripeSubscriptionImmediately(
    subscriptionId: string,
  ): Promise<{ id: string; status: string }> {
    this.assertStripeReady();
    const secretKey = envValue('STRIPE_SECRET_KEY');
    const id = subscriptionId.trim();
    if (!id) throw new BadRequestException('Stripe subscription id is required');
    let response: Response;
    try {
      response = await fetch(`https://api.stripe.com/v1/subscriptions/${encodeURIComponent(id)}`, {
        method: 'DELETE',
        headers: { Authorization: `Bearer ${secretKey}` },
      });
    } catch (error: any) {
      throw new BadGatewayException(
        `Could not reach Stripe to replace the old membership: ${error?.message ?? 'network error'}`,
      );
    }
    const data: any = await response.json().catch(() => null);
    if (!response.ok) {
      const detail =
        typeof data?.error?.message === 'string' && data.error.message.trim()
          ? data.error.message.trim()
          : `Stripe returned HTTP ${response.status}`;
      throw new BadGatewayException(`Stripe could not replace the old membership: ${detail}`);
    }
    return { id, status: typeof data?.status === 'string' ? data.status : 'canceled' };
  }

  /** Verifies the `Stripe-Signature` header against the raw request body. */
  verifyStripeWebhook(rawBody: Buffer, signatureHeader: string): StripeEvent {
    const webhookSecret = envValue('STRIPE_WEBHOOK_SECRET');
    if (!webhookSecret) {
      throw new ServiceUnavailableException(
        'Stripe webhooks are not configured. Set STRIPE_WEBHOOK_SECRET in backend/.env and restart the API.',
      );
    }
    if (!signatureHeader || !signatureHeader.trim()) {
      throw new UnauthorizedException('Missing Stripe-Signature header');
    }

    let timestamp = '';
    const signatures: string[] = [];
    for (const part of signatureHeader.split(',')) {
      const separator = part.indexOf('=');
      if (separator < 0) continue;
      const key = part.slice(0, separator).trim();
      const value = part.slice(separator + 1).trim();
      if (key === 't') timestamp = value;
      if (key === 'v1' && value) signatures.push(value);
    }
    if (!/^\d+$/.test(timestamp) || signatures.length === 0) {
      throw new UnauthorizedException('Malformed Stripe-Signature header');
    }
    const timestampSeconds = Number(timestamp);
    const nowSeconds = Math.floor(Date.now() / 1000);
    if (!Number.isFinite(timestampSeconds) || Math.abs(nowSeconds - timestampSeconds) > 300) {
      throw new UnauthorizedException('Stripe webhook timestamp is outside the tolerance window');
    }

    const raw = Buffer.isBuffer(rawBody) ? rawBody : Buffer.from(String(rawBody ?? ''), 'utf8');
    const expected = createHmac('sha256', webhookSecret)
      .update(`${timestamp}.`)
      .update(raw)
      .digest();
    const valid = signatures.some((candidate) => {
      if (!/^[a-f0-9]{64}$/i.test(candidate)) return false;
      const supplied = Buffer.from(candidate, 'hex');
      return supplied.length === expected.length && timingSafeEqual(supplied, expected);
    });
    if (!valid) throw new UnauthorizedException('Invalid Stripe webhook signature');

    let event: any;
    try {
      event = JSON.parse(raw.toString('utf8'));
    } catch {
      throw new BadRequestException('Stripe webhook payload is not valid JSON');
    }
    if (!event || typeof event.type !== 'string' || !event.data || typeof event.data.object !== 'object') {
      throw new BadRequestException('Stripe webhook payload is missing an event type or object');
    }
    return event as StripeEvent;
  }

  // ---------------------------------------------------------------------------
  // Google Play Billing (Android)
  // ---------------------------------------------------------------------------

  private async googleAccessToken(config: GoogleConfig): Promise<string> {
    const now = Math.floor(Date.now() / 1000);
    const header = base64UrlJson({ alg: 'RS256', typ: 'JWT' });
    const payload = base64UrlJson({
      iss: config.clientEmail,
      scope: 'https://www.googleapis.com/auth/androidpublisher',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    });
    const unsigned = `${header}.${payload}`;
    let signature: string;
    try {
      signature = createSign('RSA-SHA256')
        .update(unsigned)
        .sign(config.privateKey, 'base64url');
    } catch {
      throw new ServiceUnavailableException(
        'Google Play Billing credentials are invalid: the service-account private key could not sign a token.',
      );
    }
    const assertion = `${unsigned}.${signature}`;
    let response: Response;
    try {
      response = await fetch('https://oauth2.googleapis.com/token', {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({
          grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
          assertion,
        }).toString(),
      });
    } catch (error: any) {
      throw new BadGatewayException(
        `Could not reach Google OAuth: ${error?.message ?? 'network error'}`,
      );
    }
    const data: any = await response.json().catch(() => null);
    if (!response.ok || typeof data?.access_token !== 'string' || !data.access_token) {
      const detail =
        typeof data?.error_description === 'string'
          ? data.error_description
          : `HTTP ${response.status}`;
      throw new BadGatewayException(`Google Play authentication failed: ${detail}`);
    }
    return data.access_token;
  }

  /**
   * Verifies a Google Play consumable purchase with the Android Publisher API
   * and consumes it so the same coin package can be bought again. Only then may
   * the wallet be credited.
   */
  async verifyAndConsumeGooglePlayPurchase(
    pkg: CoinPackage,
    purchaseToken: string,
  ): Promise<{ providerRef: string; orderId: string | null }> {
    this.assertGooglePlayReady();
    const config = this.googleConfig().config as GoogleConfig;
    const accessToken = await this.googleAccessToken(config);
    const purchaseUrl =
      'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/' +
      `${encodeURIComponent(config.packageName)}/purchases/products/` +
      `${encodeURIComponent(pkg.productId)}/tokens/${encodeURIComponent(purchaseToken)}`;

    let verifyResponse: Response;
    try {
      verifyResponse = await fetch(purchaseUrl, {
        headers: { Authorization: `Bearer ${accessToken}`, Accept: 'application/json' },
      });
    } catch (error: any) {
      throw new BadGatewayException(
        `Could not reach Google Play to verify the purchase: ${error?.message ?? 'network error'}`,
      );
    }
    const purchase: any = await verifyResponse.json().catch(() => null);
    if (verifyResponse.status === 401 || verifyResponse.status === 403) {
      throw new BadGatewayException(
        `Google Play rejected the server credentials (HTTP ${verifyResponse.status}). Check the service account and Android Publisher API access.`,
      );
    }
    if (verifyResponse.status === 400 || verifyResponse.status === 404) {
      throw new BadRequestException(
        'Google Play did not recognize this purchase token for this package and product.',
      );
    }
    if (!verifyResponse.ok) {
      throw new BadGatewayException(
        `Google Play purchase verification failed (HTTP ${verifyResponse.status}).`,
      );
    }
    if (purchase?.purchaseState === 1) {
      throw new BadRequestException('Google Play purchase is still pending and cannot be credited yet.');
    }
    if (purchase?.purchaseState !== 0) {
      throw new BadRequestException('Google Play purchase is not in a purchased state.');
    }
    if (purchase?.consumptionState === 1) {
      throw new BadRequestException('This Google Play purchase token has already been consumed.');
    }

    let consumeResponse: Response;
    try {
      consumeResponse = await fetch(`${purchaseUrl}:consume`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${accessToken}`,
          'Content-Type': 'application/json',
        },
        body: '{}',
      });
    } catch (error: any) {
      throw new BadGatewayException(
        `Google Play purchase was verified but could not be consumed: ${error?.message ?? 'network error'}`,
      );
    }
    if (consumeResponse.status === 400 || consumeResponse.status === 409) {
      throw new BadRequestException('Google Play could not consume this purchase; it may already have been used.');
    }
    if (!consumeResponse.ok) {
      throw new BadGatewayException(
        `Google Play could not consume the purchase (HTTP ${consumeResponse.status}).`,
      );
    }
    return {
      providerRef: `google:${purchaseToken}`,
      orderId: typeof purchase?.orderId === 'string' ? purchase.orderId : null,
    };
  }

  // ---------------------------------------------------------------------------
  // Apple In-App Purchase (iOS)
  // ---------------------------------------------------------------------------

  /** Uses the transaction id supplied by StoreKit, or extracts it from a StoreKit 2 JWS. */
  resolveAppleTransactionId(transactionId: unknown, receipt: unknown): string {
    let txId = typeof transactionId === 'string' ? transactionId.trim() : '';
    if (!txId && typeof receipt === 'string' && receipt.split('.').length === 3) {
      try {
        const payload = decodeJwtPayload(receipt.trim());
        if (typeof payload.transactionId === 'string') txId = payload.transactionId.trim();
      } catch {
        // Fall through to the honest validation error below.
      }
    }
    if (!txId) {
      throw new BadRequestException(
        'Apple transaction id is required. Update the app or send the StoreKit transaction id.',
      );
    }
    return txId;
  }

  private appleDeveloperToken(config: AppleConfig): string {
    const iat = Math.floor(Date.now() / 1000);
    const header = base64UrlJson({ alg: 'ES256', kid: config.keyId, typ: 'JWT' });
    const payload = base64UrlJson({
      iss: config.issuerId,
      iat,
      exp: iat + 300,
      aud: 'appstoreconnect-v1',
      bid: config.bundleId,
    });
    const unsigned = `${header}.${payload}`;
    let signature: string;
    try {
      signature = createSign('SHA256')
        .update(unsigned)
        .sign({ key: config.key, dsaEncoding: 'ieee-p1363' })
        .toString('base64url');
    } catch {
      throw new ServiceUnavailableException(
        'Apple In-App Purchase credentials are invalid: APPLE_PRIVATE_KEY could not sign a token.',
      );
    }
    return `${unsigned}.${signature}`;
  }

  /**
   * Looks the transaction up with Apple's App Store Server API, so the product,
   * bundle and revocation state come from Apple rather than trusting the client.
   */
  async verifyAppleTransaction(
    pkg: CoinPackage,
    transactionId: string,
  ): Promise<{ providerRef: string; transactionId: string }> {
    this.assertAppleReady();
    const config = this.appleConfig().config as AppleConfig;
    const token = this.appleDeveloperToken(config);
    const url = `${config.baseUrl}/inApps/v1/transactions/${encodeURIComponent(transactionId)}`;
    let response: Response;
    try {
      response = await fetch(url, {
        headers: { Authorization: `Bearer ${token}`, Accept: 'application/json' },
      });
    } catch (error: any) {
      throw new BadGatewayException(
        `Could not reach the App Store Server API: ${error?.message ?? 'network error'}`,
      );
    }
    const data: any = await response.json().catch(() => null);
    if (response.status === 401 || response.status === 403) {
      throw new BadGatewayException(
        `Apple App Store Server API rejected the server credentials (HTTP ${response.status}). Check APPLE_ISSUER_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY and APPLE_BUNDLE_ID.`,
      );
    }
    if (response.status === 400 || response.status === 404) {
      throw new BadRequestException(
        `Apple transaction was not found in the ${config.environment} App Store environment (HTTP ${response.status}).`,
      );
    }
    if (!response.ok) {
      throw new BadGatewayException(
        `Apple App Store Server API verification failed (HTTP ${response.status}).`,
      );
    }
    if (typeof data?.signedTransactionInfo !== 'string') {
      throw new BadGatewayException('Apple App Store Server API returned an unexpected response.');
    }
    let transaction: Record<string, any>;
    try {
      transaction = decodeJwtPayload(data.signedTransactionInfo);
    } catch {
      throw new BadGatewayException('Apple returned malformed transaction information.');
    }
    const verifiedTxId =
      typeof transaction.transactionId === 'string' ? transaction.transactionId.trim() : '';
    if (!verifiedTxId || verifiedTxId !== transactionId) {
      throw new BadRequestException('Apple transaction id does not match the verified transaction.');
    }
    if (transaction.bundleId !== config.bundleId) {
      throw new BadRequestException('Apple transaction is for a different app bundle.');
    }
    if (transaction.productId !== pkg.productId) {
      throw new BadRequestException('Apple transaction is for a different coin package product.');
    }
    if (transaction.revocationDate) {
      throw new BadRequestException('Apple transaction has been revoked or refunded.');
    }
    if (typeof transaction.quantity === 'number' && transaction.quantity !== 1) {
      throw new BadRequestException('Apple transaction quantity must be 1 for a coin package.');
    }
    return { providerRef: `apple:${verifiedTxId}`, transactionId: verifiedTxId };
  }
}
