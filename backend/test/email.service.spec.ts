import { ServiceUnavailableException } from '@nestjs/common';

const sendMail = jest.fn();
const createTransport = jest.fn(() => ({ sendMail }));

jest.mock('nodemailer', () => ({
  createTransport: (...args: any[]) => (createTransport as any)(...args),
}));

import {
  EMAIL_NOT_CONFIGURED_MESSAGE,
  EmailService,
  readSmtpSettings,
} from '../src/auth/email.service';

describe('EmailService', () => {
  const originalEnv = { ...process.env };

  beforeEach(() => {
    process.env = { ...originalEnv };
    delete process.env.SMTP_HOST;
    delete process.env.SMTP_PORT;
    delete process.env.SMTP_SECURE;
    delete process.env.SMTP_USER;
    delete process.env.SMTP_PASS;
    delete process.env.SMTP_FROM;
    delete process.env.SMTP_REPLY_TO;
    sendMail.mockReset();
    createTransport.mockClear();
  });

  afterAll(() => {
    process.env = originalEnv;
  });

  it('reads SMTP settings with provider-friendly defaults', () => {
    expect(readSmtpSettings()).toBeNull();
    process.env.SMTP_HOST = 'smtp.example.com';
    process.env.SMTP_FROM = 'Pulse <no-reply@example.com>';
    process.env.SMTP_USER = 'apikey';
    process.env.SMTP_PASS = 'secret';
    expect(readSmtpSettings()).toEqual({
      host: 'smtp.example.com',
      port: 587,
      secure: false,
      user: 'apikey',
      pass: 'secret',
      from: 'Pulse <no-reply@example.com>',
      replyTo: undefined,
    });

    process.env.SMTP_SECURE = 'true';
    process.env.SMTP_REPLY_TO = 'support@example.com';
    expect(readSmtpSettings()).toMatchObject({
      port: 465,
      secure: true,
      replyTo: 'support@example.com',
    });

    process.env.SMTP_PORT = '2525';
    expect(readSmtpSettings()?.port).toBe(2525);
  });

  it('fails honestly when SMTP is not configured', async () => {
    const service = new EmailService();
    expect(service.isConfigured()).toBe(false);
    const error = await service
      .sendVerificationCode('new@example.com', '123456', 10)
      .catch((e) => e);
    expect(error).toBeInstanceOf(ServiceUnavailableException);
    expect(error.message).toBe(EMAIL_NOT_CONFIGURED_MESSAGE);
    expect(createTransport).not.toHaveBeenCalled();
  });

  it('sends the six-digit code over SMTP with auth and reports the expiry', async () => {
    process.env.SMTP_HOST = 'smtp.example.com';
    process.env.SMTP_PORT = '465';
    process.env.SMTP_SECURE = 'true';
    process.env.SMTP_USER = 'apikey';
    process.env.SMTP_PASS = 'secret';
    process.env.SMTP_FROM = 'Pulse <no-reply@example.com>';
    sendMail.mockResolvedValue({ accepted: ['new@example.com'], rejected: [] });

    const service = new EmailService();
    expect(service.isConfigured()).toBe(true);
    await service.sendVerificationCode('new@example.com', '042917', 10);

    expect(createTransport).toHaveBeenCalledWith(
      expect.objectContaining({
        host: 'smtp.example.com',
        port: 465,
        secure: true,
        auth: { user: 'apikey', pass: 'secret' },
      }),
    );
    expect(sendMail).toHaveBeenCalledWith(
      expect.objectContaining({
        from: 'Pulse <no-reply@example.com>',
        to: 'new@example.com',
        subject: 'Your Pulse verification code',
      }),
    );
    const mail = sendMail.mock.calls[0][0];
    expect(mail.text).toContain('042917');
    expect(mail.text).toContain('expires in 10 minutes');
    expect(mail.html).toContain('042917');
    expect(mail.html).toContain('10 minutes');
  });

  it('omits SMTP auth for unauthenticated local relays', async () => {
    process.env.SMTP_HOST = '127.0.0.1';
    process.env.SMTP_PORT = '1025';
    process.env.SMTP_FROM = 'Pulse <no-reply@pulse.local>';
    sendMail.mockResolvedValue({ accepted: ['new@example.com'], rejected: [] });

    await new EmailService().sendVerificationCode('new@example.com', '123456', 5);
    expect(createTransport).toHaveBeenCalledWith(
      expect.objectContaining({ host: '127.0.0.1', port: 1025, auth: undefined }),
    );
  });

  it('maps SMTP delivery failures to a 503 without leaking provider details', async () => {
    process.env.SMTP_HOST = 'smtp.example.com';
    process.env.SMTP_FROM = 'Pulse <no-reply@example.com>';
    sendMail.mockRejectedValue(new Error('535 authentication failed for secret'));

    const error = await new EmailService()
      .sendVerificationCode('new@example.com', '123456', 5)
      .catch((e) => e);
    expect(error).toBeInstanceOf(ServiceUnavailableException);
    expect(error.message).toBe(
      'Could not send the verification email. Check the SMTP settings and try again.',
    );
    expect(error.message).not.toContain('secret');
  });

  it('treats a rejected recipient as a delivery failure', async () => {
    process.env.SMTP_HOST = 'smtp.example.com';
    process.env.SMTP_FROM = 'Pulse <no-reply@example.com>';
    sendMail.mockResolvedValue({ accepted: [], rejected: ['new@example.com'] });

    await expect(
      new EmailService().sendVerificationCode('new@example.com', '123456', 5),
    ).rejects.toBeInstanceOf(ServiceUnavailableException);
  });
});
