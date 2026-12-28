import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

const SUPPORTED_LANGUAGES = [
  { code: 'en', label: 'English', nativeLabel: 'English' },
  { code: 'es', label: 'Spanish', nativeLabel: 'Español' },
  { code: 'fr', label: 'French', nativeLabel: 'Français' },
  { code: 'pt', label: 'Portuguese', nativeLabel: 'Português' },
  { code: 'ar', label: 'Arabic', nativeLabel: 'العربية' },
  { code: 'zh', label: 'Chinese', nativeLabel: '中文' },
  { code: 'id', label: 'Indonesian', nativeLabel: 'Bahasa Indonesia' },
  { code: 'de', label: 'German', nativeLabel: 'Deutsch' },
  { code: 'it', label: 'Italian', nativeLabel: 'Italiano' },
  { code: 'ru', label: 'Russian', nativeLabel: 'Русский' },
  { code: 'ja', label: 'Japanese', nativeLabel: '日本語' },
  { code: 'ko', label: 'Korean', nativeLabel: '한국어' },
  { code: 'hi', label: 'Hindi', nativeLabel: 'हिन्दी' },
  { code: 'tr', label: 'Turkish', nativeLabel: 'Türkçe' },
];

@Injectable()
export class SettingsService {
  constructor(private readonly prisma: PrismaService) {}

  // ---------------------------------------------------------------------------
  // Language settings (Page 56)
  // ---------------------------------------------------------------------------

  getSupportedLanguages() {
    return { languages: SUPPORTED_LANGUAGES };
  }

  async getLanguage(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { language: true },
    });
    if (!user) throw new NotFoundException('Account not found');
    return { language: user.language };
  }

  async setLanguage(userId: string, language: string) {
    const valid = SUPPORTED_LANGUAGES.map((l) => l.code);
    if (!valid.includes(language)) {
      throw new BadRequestException('Unsupported language');
    }
    await this.prisma.user.update({ where: { id: userId }, data: { language } });
    return { language };
  }

  // ---------------------------------------------------------------------------
  // Help & Support (Page 57)
  // ---------------------------------------------------------------------------

  async createSupportTicket(userId: string, body: any) {
    const input = body && typeof body === 'object' ? body : {};
    const subject = (input.subject as string)?.trim();
    const message = (input.message as string)?.trim();
    if (!subject) throw new BadRequestException('Subject is required');
    if (!message) throw new BadRequestException('Message is required');
    const type = (input.type as string) ?? 'OTHER';
    const validTypes = ['COMPLAINT', 'TECHNICAL_ISSUE', 'CONTACT_SUPPORT', 'OTHER'];
    if (!validTypes.includes(type)) throw new BadRequestException('Invalid ticket type');

    const ticket = await this.prisma.supportTicket.create({
      data: { userId, type, subject, message },
    });
    return { created: true, ticketId: ticket.id, status: ticket.status };
  }

  async listSupportTickets(userId: string) {
    const tickets = await this.prisma.supportTicket.findMany({
      where: { userId },
      orderBy: { createdAt: 'desc' },
      select: { id: true, type: true, subject: true, status: true, createdAt: true },
    });
    return { items: tickets };
  }

  // ---------------------------------------------------------------------------
  // App info (Page 55)
  // ---------------------------------------------------------------------------

  getAppInfo() {
    return {
      appName: 'Pulse',
      version: '1.0.0',
      buildNumber: '1',
      termsUrl: 'https://pulse.local/terms',
      privacyPolicyUrl: 'https://pulse.local/privacy',
      supportEmail: 'support@pulse.local',
    };
  }
}
