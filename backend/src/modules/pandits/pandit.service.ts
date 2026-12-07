import { PrismaClient } from '@prisma/client';
import { IapService } from '../iap/iap.service.js';

export class PremiumRequiredError extends Error {
  public readonly statusCode = 403;
  public readonly code = 'PREMIUM_REQUIRED';
  constructor(
    message = 'Verified Pandit consultations require an active Gold, Platinum, or Diamond subscription.'
  ) {
    super(message);
    this.name = 'PremiumRequiredError';
  }
}

export class PanditService {
  private static prisma = new PrismaClient();

  /**
   * Backend-enforced entitlement check: ONLY active Gold, Platinum, or Diamond
   * subscribers whose subscription has been verified by the backend may access
   * verified Pandit consultations.
   */
  public static async assertActivePaidEntitlement(userId: string) {
    const entitlement = await IapService.getEntitlementStatus(userId);
    if (
      !entitlement ||
      !entitlement.isSubscribed ||
      !['gold', 'platinum', 'diamond'].includes(entitlement.tier)
    ) {
      throw new PremiumRequiredError();
    }
    return entitlement;
  }

  public static async listVerifiedPandits(userId: string) {
    await this.assertActivePaidEntitlement(userId);
    return this.prisma.verifiedPandit.findMany({
      where: { isVerified: true },
      orderBy: [{ isAvailable: 'desc' }, { experienceYears: 'desc' }],
    });
  }

  public static async startConsultation(params: {
    userId: string;
    panditId: string;
    channel: 'chat' | 'audio_call';
  }) {
    await this.assertActivePaidEntitlement(params.userId);

    const pandit = await this.prisma.verifiedPandit.findFirst({
      where: { id: params.panditId, isVerified: true },
    });
    if (!pandit) {
      throw new Error('Verified Pandit not found.');
    }
    if (!pandit.isAvailable) {
      throw new Error(`${pandit.name} is currently unavailable.`);
    }

    return this.prisma.consultation.create({
      data: {
        userId: params.userId,
        expertId: pandit.id,
        expertName: pandit.name,
        type: params.channel,
        status: 'active',
        ratePerMinute: pandit.ratePerMinute ?? 0,
        chatMessages: [],
      },
    });
  }

  public static async sendConsultationMessage(params: {
    userId: string;
    consultationId: string;
    text: string;
  }) {
    await this.assertActivePaidEntitlement(params.userId);

    const consultation = await this.prisma.consultation.findFirst({
      where: { id: params.consultationId, userId: params.userId },
    });
    if (!consultation) {
      throw new Error('Consultation not found.');
    }

    const existingMessages = Array.isArray(consultation.chatMessages)
      ? (consultation.chatMessages as any[])
      : [];

    const nextMessages = [
      ...existingMessages,
      {
        sender: 'user',
        text: params.text.trim(),
        timestamp: new Date().toISOString(),
      },
    ];

    return this.prisma.consultation.update({
      where: { id: consultation.id },
      data: { chatMessages: nextMessages },
    });
  }

  public static async listUserConsultations(userId: string) {
    await this.assertActivePaidEntitlement(userId);
    return this.prisma.consultation.findMany({
      where: { userId },
      orderBy: { startedAt: 'desc' },
      take: 20,
    });
  }
}
