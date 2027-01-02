import { createHmac, randomInt, timingSafeEqual } from 'crypto';

export const EMAIL_CODE_LENGTH = 6;
export const DEFAULT_EMAIL_CODE_TTL_MINUTES = 10;
export const DEFAULT_EMAIL_RESEND_COOLDOWN_SECONDS = 60;
export const DEFAULT_EMAIL_MAX_ATTEMPTS = 5;
export const MIN_PASSWORD_LENGTH = 8;

export function passwordResetCodeTtlMinutes(): number {
  const parsed = Number.parseInt(process.env.PASSWORD_RESET_TTL_MINUTES ?? '', 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : emailCodeTtlMinutes();
}

export function passwordResetCodeTtlMs(): number {
  return passwordResetCodeTtlMinutes() * 60 * 1000;
}

export function passwordResetResendCooldownSeconds(): number {
  const parsed = Number.parseInt(process.env.PASSWORD_RESET_RESEND_COOLDOWN_SECONDS ?? '', 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : emailResendCooldownSeconds();
}

export function passwordResetMaxAttempts(): number {
  const parsed = Number.parseInt(process.env.PASSWORD_RESET_MAX_ATTEMPTS ?? '', 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : emailMaxAttempts();
}

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export function normalizeEmail(raw?: string | null): string | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim().toLowerCase();
  return trimmed.length ? trimmed : null;
}

export function isValidEmail(email: string): boolean {
  return email.length <= 254 && EMAIL_PATTERN.test(email);
}

export function generateVerificationCode(): string {
  return randomInt(0, 10 ** EMAIL_CODE_LENGTH)
    .toString()
    .padStart(EMAIL_CODE_LENGTH, '0');
}

function verificationCodePepper(): string {
  return (
    process.env.EMAIL_CODE_SECRET ||
    process.env.JWT_ACCESS_SECRET ||
    'development-email-code-secret'
  );
}

export function hashVerificationCode(userId: string, code: string): string {
  return createHmac('sha256', verificationCodePepper())
    .update(`${userId}:${code}`)
    .digest('hex');
}

/** Password reset codes are domain-separated from email verification codes. */
export function hashPasswordResetCode(userId: string, code: string): string {
  return createHmac('sha256', verificationCodePepper())
    .update(`password-reset:${userId}:${code}`)
    .digest('hex');
}

export function newPasswordError(password: unknown): string | null {
  if (typeof password !== 'string' || password.length === 0) {
    return 'New password is required';
  }
  if (password.length < MIN_PASSWORD_LENGTH) {
    return `New password must be at least ${MIN_PASSWORD_LENGTH} characters`;
  }
  if (password.length > 128) {
    return 'New password must be 128 characters or fewer';
  }
  return null;
}

export function codeHashesMatch(storedHash: string, computedHash: string): boolean {
  const stored = Buffer.from(storedHash, 'hex');
  const computed = Buffer.from(computedHash, 'hex');
  if (stored.length !== computed.length) return false;
  return timingSafeEqual(stored, computed);
}

function positiveIntFromEnv(name: string, fallback: number): number {
  const parsed = Number.parseInt(process.env[name] ?? '', 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

export function emailCodeTtlMinutes(): number {
  return positiveIntFromEnv('EMAIL_VERIFICATION_TTL_MINUTES', DEFAULT_EMAIL_CODE_TTL_MINUTES);
}

export function emailCodeTtlMs(): number {
  return emailCodeTtlMinutes() * 60 * 1000;
}

export function emailResendCooldownSeconds(): number {
  return positiveIntFromEnv(
    'EMAIL_VERIFICATION_RESEND_COOLDOWN_SECONDS',
    DEFAULT_EMAIL_RESEND_COOLDOWN_SECONDS,
  );
}

export function emailMaxAttempts(): number {
  return positiveIntFromEnv('EMAIL_VERIFICATION_MAX_ATTEMPTS', DEFAULT_EMAIL_MAX_ATTEMPTS);
}
