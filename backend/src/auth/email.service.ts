import { Injectable, Logger, ServiceUnavailableException } from '@nestjs/common';
import * as nodemailer from 'nodemailer';
import type { Transporter } from 'nodemailer';

export const EMAIL_NOT_CONFIGURED_MESSAGE =
  'Email delivery is not configured. Set SMTP_HOST and SMTP_FROM (plus SMTP_USER and SMTP_PASS when your provider requires authentication) in backend/.env and restart the API.';

export interface SmtpSettings {
  host: string;
  port: number;
  secure: boolean;
  user?: string;
  pass?: string;
  from: string;
  replyTo?: string;
}

function parseBool(value: string | undefined, fallback: boolean): boolean {
  if (value == null || value.trim() === '') return fallback;
  return ['1', 'true', 'yes', 'on'].includes(value.trim().toLowerCase());
}

export function readSmtpSettings(env: NodeJS.ProcessEnv = process.env): SmtpSettings | null {
  const host = env.SMTP_HOST?.trim();
  const from = env.SMTP_FROM?.trim();
  if (!host || !from) return null;

  const secure = parseBool(env.SMTP_SECURE, false);
  const configuredPort = Number.parseInt(env.SMTP_PORT ?? '', 10);
  const port = Number.isFinite(configuredPort) && configuredPort > 0
    ? configuredPort
    : secure
      ? 465
      : 587;
  const user = env.SMTP_USER?.trim() || undefined;
  const pass = env.SMTP_PASS || undefined;
  const replyTo = env.SMTP_REPLY_TO?.trim() || undefined;

  return { host, port, secure, user, pass, from, replyTo };
}

function maskEmail(email: string): string {
  const at = email.lastIndexOf('@');
  if (at <= 0) return '***';
  const local = email.slice(0, at);
  return `${local.slice(0, 1)}***${email.slice(at)}`;
}

@Injectable()
export class EmailService {
  private readonly logger = new Logger(EmailService.name);
  private readonly settings: SmtpSettings | null;
  private transporter: Transporter | null = null;

  constructor() {
    this.settings = readSmtpSettings();
  }

  isConfigured(): boolean {
    return this.settings !== null;
  }

  async sendVerificationCode(to: string, code: string, expiresInMinutes: number): Promise<void> {
    const settings = this.settings;
    if (!settings) throw new ServiceUnavailableException(EMAIL_NOT_CONFIGURED_MESSAGE);

    const text = [
      `Your Pulse verification code is: ${code}`,
      '',
      `Enter this code in the app to finish verifying your email address. It expires in ${expiresInMinutes} minute${expiresInMinutes === 1 ? '' : 's'}.`,
      'If you did not request this code, you can ignore this email.',
    ].join('\n');

    const html = `<!doctype html>
<html>
  <body style="margin:0;padding:24px;background:#f4f3ff;font-family:Arial,Helvetica,sans-serif;color:#20243a;">
    <div style="max-width:480px;margin:0 auto;background:#ffffff;border-radius:16px;padding:32px;">
      <h1 style="margin:0 0 8px;font-size:24px;">Verify your email</h1>
      <p style="margin:0 0 20px;line-height:1.5;">Enter this six-digit code in the Pulse app to finish creating your account:</p>
      <p style="margin:0 0 20px;font-size:34px;font-weight:800;letter-spacing:8px;color:#6c63ff;">${code}</p>
      <p style="margin:0 0 12px;line-height:1.5;">The code expires in ${expiresInMinutes} minute${expiresInMinutes === 1 ? '' : 's'}.</p>
      <p style="margin:0;color:#777c86;font-size:13px;line-height:1.5;">If you did not create a Pulse account, you can ignore this email.</p>
    </div>
  </body>
</html>`;

    await this.sendCodeEmail({
      to,
      subject: 'Your Pulse verification code',
      text,
      html,
      logLabel: 'verification',
      failureMessage:
        'Could not send the verification email. Check the SMTP settings and try again.',
    });
  }

  async sendPasswordResetCode(to: string, code: string, expiresInMinutes: number): Promise<void> {
    const settings = this.settings;
    if (!settings) throw new ServiceUnavailableException(EMAIL_NOT_CONFIGURED_MESSAGE);

    const text = [
      `Your Pulse password reset code is: ${code}`,
      '',
      `Enter this code in the app to set a new password. It expires in ${expiresInMinutes} minute${expiresInMinutes === 1 ? '' : 's'}.`,
      'If you did not request a password reset, you can ignore this email. Your password will not change.',
    ].join('\n');

    const html = `<!doctype html>
<html>
  <body style="margin:0;padding:24px;background:#f2f7fc;font-family:Arial,Helvetica,sans-serif;color:#142133;">
    <div style="max-width:480px;margin:0 auto;background:#ffffff;border-radius:18px;padding:32px;border-top:6px solid #2AA4E8;">
      <h1 style="margin:0 0 8px;font-size:24px;color:#142133;">Reset your Pulse password</h1>
      <p style="margin:0 0 20px;line-height:1.5;color:#3f4b5b;">Enter this six-digit code in the Pulse app to choose a new password:</p>
      <p style="margin:0 0 20px;font-size:34px;font-weight:800;letter-spacing:8px;color:#2AA4E8;">${code}</p>
      <p style="margin:0 0 12px;line-height:1.5;color:#3f4b5b;">The code expires in ${expiresInMinutes} minute${expiresInMinutes === 1 ? '' : 's'}.</p>
      <p style="margin:0;color:#6b7a8f;font-size:13px;line-height:1.5;">If you did not request a password reset, you can ignore this email. Your password will not change.</p>
    </div>
  </body>
</html>`;

    await this.sendCodeEmail({
      to,
      subject: 'Reset your Pulse password',
      text,
      html,
      logLabel: 'password reset',
      failureMessage:
        'Could not send the password reset email. Check the SMTP settings and try again.',
    });
  }

  private async sendCodeEmail(input: {
    to: string;
    subject: string;
    text: string;
    html: string;
    logLabel: string;
    failureMessage: string;
  }): Promise<void> {
    const settings = this.settings;
    if (!settings) throw new ServiceUnavailableException(EMAIL_NOT_CONFIGURED_MESSAGE);

    try {
      const info = await this.getTransporter().sendMail({
        from: settings.from,
        to: input.to,
        replyTo: settings.replyTo,
        subject: input.subject,
        text: input.text,
        html: input.html,
      });
      if (Array.isArray(info.rejected) && info.rejected.length > 0) {
        throw new Error(`SMTP rejected recipient ${maskEmail(input.to)}`);
      }
    } catch (error) {
      const detail = error instanceof Error ? error.message : 'unknown SMTP error';
      this.logger.error(
        `Could not send ${input.logLabel} email to ${maskEmail(input.to)}: ${detail}`,
      );
      throw new ServiceUnavailableException(input.failureMessage);
    }
  }

  private getTransporter(): Transporter {
    const settings = this.settings;
    if (!settings) throw new ServiceUnavailableException(EMAIL_NOT_CONFIGURED_MESSAGE);
    if (!this.transporter) {
      const auth = settings.user && settings.pass
        ? { user: settings.user, pass: settings.pass }
        : undefined;
      this.transporter = nodemailer.createTransport({
        host: settings.host,
        port: settings.port,
        secure: settings.secure,
        auth,
        connectionTimeout: 10_000,
        greetingTimeout: 10_000,
        socketTimeout: 20_000,
      });
    }
    return this.transporter;
  }
}
