import Fastify from 'fastify';
import websocket from '@fastify/websocket';
import rateLimit from '@fastify/rate-limit';
import { z } from 'zod';
import corsPlugin from './plugins/cors.plugin.js';
import swaggerPlugin from './plugins/swagger.plugin.js';
import authPlugin, { JwtVerificationOptions } from './plugins/auth.plugin.js';
import { AuthService } from './modules/auth/auth.service.js';
import { NotificationService } from './modules/notifications/notification.service.js';
import { VedicAstronomyEngine } from './modules/astrology/ephemeris.engine.js';
import {
  AiAstrologyService,
  AiServiceUnavailableError,
  InvalidPalmImageError,
} from './modules/ai/ai.service.js';
import { IapService } from './modules/iap/iap.service.js';
import { SUBSCRIPTION_PRODUCT_CATALOG } from './modules/iap/entitlements.js';
import { PanditService, PremiumRequiredError } from './modules/pandits/pandit.service.js';
import { ConsultationSocketHub } from './modules/consultations/consultation.socket.js';
import { env } from './config/env.js';

const syncProfileSchema = z.object({
  displayName: z.string().max(100).optional(),
  zodiacSign: z.string().max(40).optional(),
  avatarUrl: z.string().url().max(500).optional(),
});

const updateProfileSchema = z.object({
  displayName: z.string().min(1).max(100).optional(),
  zodiacSign: z.string().min(1).max(40).optional(),
});

export async function buildServer(options?: { jwtOptions?: JwtVerificationOptions }) {
  const server = Fastify({
    bodyLimit: 30 * 1024 * 1024, // 30 MB payload limit for high-resolution palm photos
    logger:
      process.env.NODE_ENV === 'test'
        ? false
        : {
            level: 'info',
            transport: {
              target: 'pino-pretty',
              options: { colorize: true },
            },
          },
  });

  // Register core plugins
  await server.register(corsPlugin);
  await server.register(swaggerPlugin);
  await server.register(websocket);
  await server.register(rateLimit, {
    global: true,
    max: 100,
    timeWindow: '1 minute',
  });
  await server.register(authPlugin, { jwtOptions: options?.jwtOptions });

  // ── Root & Health Check ─────────────────────────────────────────────────────
  server.get('/', async () => ({
    service: 'AstroZen Backend API',
    version: '1.0.0',
    status: 'online',
    documentation: '/docs',
    timestamp: new Date().toISOString(),
  }));

  server.get('/health', async () => ({
    status: 'ok',
    service: 'AstroZen Backend API',
    timestamp: new Date().toISOString(),
  }));

  server.get('/api/v1/health', async () => ({
    status: 'healthy',
    uptime: process.uptime(),
    timestamp: new Date().toISOString(),
  }));

  // ── Authentication & User Profiles (Supabase Verified) ──────────────────────
  server.post(
    '/api/v1/auth/sync',
    {
      preHandler: [server.authenticateTokenOnly],
      config: {
        rateLimit: {
          max: 20,
          timeWindow: '1 minute',
        },
      },
    },
    async (req, reply) => {
      const parsedBody = syncProfileSchema.safeParse(req.body ?? {});
      if (!parsedBody.success) {
        return reply.status(400).send({
          success: false,
          error: 'ValidationError',
          details: parsedBody.error.flatten().fieldErrors,
        });
      }

      const { supabaseUserId, email } = req.authUser;
      const user = await AuthService.syncSupabaseUser({
        supabaseAuthId: supabaseUserId,
        email,
        displayName: parsedBody.data.displayName,
        zodiacSign: parsedBody.data.zodiacSign,
        avatarUrl: parsedBody.data.avatarUrl,
      });

      return reply.send({ success: true, user });
    }
  );

  server.get('/api/v1/users/me', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { userId } = req.user;
    const user = await AuthService.getUserProfile(userId);
    if (!user) {
      return reply.status(404).send({ error: 'User not found' });
    }
    return reply.send({ success: true, user });
  });

  server.put('/api/v1/users/me', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { userId } = req.user;
    const parsedBody = updateProfileSchema.safeParse(req.body ?? {});
    if (!parsedBody.success) {
      return reply.status(400).send({
        success: false,
        error: 'ValidationError',
        details: parsedBody.error.flatten().fieldErrors,
      });
    }
    const updated = await AuthService.updateUserProfile(userId, {
      displayName: parsedBody.data.displayName,
      zodiacSign: parsedBody.data.zodiacSign,
    });
    return reply.send({ success: true, user: updated });
  });

  // ── Push Notifications & Scheduled Alerts ────────────────────────────────────
  server.post('/api/v1/notifications/fcm-token', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { userId } = req.user;
    const body = (req.body as any) || {};
    if (!body.fcmToken) {
      return reply.status(400).send({ error: 'fcmToken is required' });
    }
    const user = await NotificationService.registerFcmToken(userId, body.fcmToken);
    return reply.send({ success: true, message: 'FCM token registered', fcmToken: user.fcmToken });
  });

  server.get('/api/v1/notifications', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { userId } = req.user;
    const notifications = await NotificationService.getUserNotifications(userId);
    return reply.send({ success: true, count: notifications.length, data: notifications });
  });

  server.patch('/api/v1/notifications/:id/read', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { userId } = req.user;
    const { id } = req.params as { id: string };
    await NotificationService.markAsRead(userId, id);
    return reply.send({ success: true, message: 'Notification marked as read' });
  });

  server.put('/api/v1/notifications/settings', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { userId } = req.user;
    const body = (req.body as any) || {};
    const updated = await NotificationService.updateSettings(userId, {
      notificationsEnabled: body.notificationsEnabled,
      dailyHoroscopeAlert: body.dailyHoroscopeAlert,
      rahuKaalAlert: body.rahuKaalAlert,
    });
    return reply.send({
      success: true, settings: {
        notificationsEnabled: updated.notificationsEnabled,
        dailyHoroscopeAlert: updated.dailyHoroscopeAlert,
        rahuKaalAlert: updated.rahuKaalAlert,
      }
    });
  });

  server.post('/api/v1/notifications/test-horoscope', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { userId } = req.user;
    const result = await NotificationService.generateUserDailyHoroscope(userId);
    return reply.send({ success: true, data: result?.notification, horoscope: result?.horoscope });
  });

  server.post('/api/v1/notifications/daily-horoscope/generate-my-daily', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { userId } = req.user;
    const result = await NotificationService.generateUserDailyHoroscope(userId);
    if (!result) {
      return reply.status(404).send({ error: 'User not found' });
    }
    return reply.send({ success: true, notification: result.notification, horoscope: result.horoscope });
  });

  server.post('/api/v1/notifications/daily-horoscope/trigger', async (req, reply) => {
    if (!env.INTERNAL_CRON_SECRET || req.headers['x-cron-secret'] !== env.INTERNAL_CRON_SECRET) {
      return reply.status(403).send({ error: 'Forbidden' });
    }
    const count = await NotificationService.triggerDailyHoroscopeBroadcast();
    return reply.send({ success: true, broadcastCount: count, message: `Dispatched daily Gemini horoscope to ${count} seekers` });
  });

  server.get('/api/v1/horoscope/gemini-daily', async (req, reply) => {
    const query = (req.query as any) || {};
    const sign = query.sign || 'Scorpio';
    const date = query.date;
    const horoscope = await AiAstrologyService.generateDailyHoroscope({
      zodiacSign: sign,
      date,
    });
    return reply.send({ success: true, data: horoscope });
  });

  server.post('/api/v1/notifications/test-rahu-kaal', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { userId } = req.user;
    const notification = await NotificationService.sendToUser(userId, {
      title: '⚠️ Rahu Kaal Notice Today (4:30 PM - 6:00 PM)',
      body: 'Auspicious tasks and major investments are best paused during Rahu Kaal. Recite Gayatri Mantra.',
      type: 'RAHU_KAAL',
      data: { window: '4:30 PM - 6:00 PM' },
    });
    return reply.send({ success: true, data: notification });
  });

  // ── Astrology Endpoints ─────────────────────────────────────────────────────
  server.post('/api/v1/astrology/kundli', { preHandler: [server.authenticate] }, async (req, reply) => {
    const body = (req.body as any) || {};
    const { name, dob, tob, pob, lat, lon, isTimeApproximate } = body;
    if (!dob || typeof dob !== 'string') {
      return reply.status(400).send({ error: 'Date of birth (dob) is required (DD/MM/YYYY)' });
    }
    if (!pob || typeof pob !== 'string' || pob.trim().length < 2) {
      return reply.status(400).send({ error: 'Birthplace (pob) is required for coordinate calculation' });
    }

    const timeMissing = !tob || typeof tob !== 'string' || tob.trim().length === 0;
    const effectiveTob = timeMissing ? '12:00' : tob.trim();
    const approximate = Boolean(isTimeApproximate) || timeMissing;

    const result = VedicAstronomyEngine.calculateKundli(
      (name || 'Seeker').toString(),
      dob,
      effectiveTob,
      pob.trim(),
      typeof lat === 'number' ? lat : 28.6139,
      typeof lon === 'number' ? lon : 77.2090
    );

    return reply.send({
      success: true,
      data: {
        ...result,
        isTimeApproximate: approximate,
        accuracyNote: approximate
          ? 'Birth time is missing or approximate; Lagna (Ascendant) and House cusps are approximate.'
          : 'Calculated using provided birth date, time, and location.',
      },
    });
  });

  server.post('/api/v1/astrology/matching', { preHandler: [server.authenticate] }, async (req, reply) => {
    const body = (req.body as any) || {};
    const { boyDob, girlDob } = body;
    if (!boyDob || !girlDob) {
      return reply.status(400).send({ error: 'Both boyDob and girlDob are required (DD/MM/YYYY)' });
    }
    const result = VedicAstronomyEngine.calculateGunMilan(boyDob, girlDob);
    return reply.send({ success: true, data: result });
  });

  // ── Gemini AI Services (User-Isolated, Authentic Results Only) ──────────────
  server.post('/api/v1/ai/palm-reading', {
    preHandler: [server.authenticate],
    config: { rateLimit: { max: 10, timeWindow: '1 minute' } },
  }, async (req, reply) => {
    const body = (req.body as any) || {};
    const { name, dob, time, place, imageBase64, handSide } = body;
    try {
      const reading = await AiAstrologyService.generateRoyalReading({
        userId: req.user.userId,
        name: name || 'Seeker',
        dob: dob || '',
        time: time || '',
        place: place || '',
        imageBase64,
        handSide: handSide || 'Right Hand',
      });
      return reply.send({ success: true, data: reading });
    } catch (err: any) {
      if (err instanceof InvalidPalmImageError || err instanceof AiServiceUnavailableError) {
        return reply.status(err.statusCode).send({ success: false, error: err.message });
      }
      return reply.status(500).send({ success: false, error: err?.message || 'Palm reading failed' });
    }
  });

  server.post('/api/v1/ai/astrologer-chat', {
    preHandler: [server.authenticate],
    config: { rateLimit: { max: 30, timeWindow: '1 minute' } },
  }, async (req, reply) => {
    const body = (req.body as any) || {};
    const { expertId, expertName, expertSpec, message } = body;
    if (!message || typeof message !== 'string' || message.trim().length === 0) {
      return reply.status(400).send({ error: 'Message text is required' });
    }
    try {
      const answer = await AiAstrologyService.chatWithAstrologer({
        userId: req.user.userId,
        expertId: (expertId || 'ai-vedic').toString(),
        expertName: expertName || 'AstroZen AI Vedic Guide',
        expertSpec: expertSpec || 'Vedic Astrology',
        message: message.trim(),
      });
      return reply.send({ success: true, reply: answer });
    } catch (err: any) {
      if (err instanceof AiServiceUnavailableError) {
        return reply.status(err.statusCode).send({ success: false, error: err.message });
      }
      return reply.status(500).send({ success: false, error: err?.message || 'AI chat failed' });
    }
  });

  server.post('/api/v1/horoscope/personalized', { preHandler: [server.authenticate] }, async (req, reply) => {
    const body = (req.body as any) || {};
    const sign = (body.sign || 'Aries').toString();
    const period = (body.period || 'Today').toString();
    try {
      const horoscope = await AiAstrologyService.generateDailyHoroscope({
        userId: req.user.userId,
        zodiacSign: sign,
        period,
        interests: Array.isArray(body.interests) ? body.interests.map(String) : undefined,
      });
      return reply.send({ success: true, data: horoscope });
    } catch (err: any) {
      if (err instanceof AiServiceUnavailableError) {
        return reply.status(err.statusCode).send({ success: false, error: err.message });
      }
      return reply.status(500).send({ success: false, error: err?.message || 'Horoscope generation failed' });
    }
  });

  server.post('/api/v1/ai/vastu', { preHandler: [server.authenticate] }, async (req, reply) => {
    const body = (req.body as any) || {};
    if (!body.propertyType || !body.roomOrArea || !body.orientation || !body.entranceDirection) {
      return reply.status(400).send({
        success: false,
        error: 'propertyType, roomOrArea, orientation, and entranceDirection are required.',
      });
    }
    try {
      const result = await AiAstrologyService.analyzeVastu({
        userId: req.user.userId,
        propertyType: String(body.propertyType),
        roomOrArea: String(body.roomOrArea),
        orientation: String(body.orientation),
        entranceDirection: String(body.entranceDirection),
        roomArrangement: body.roomArrangement ? String(body.roomArrangement) : undefined,
        concern: body.concern ? String(body.concern) : undefined,
        floorPlanBase64: body.floorPlanBase64 ? String(body.floorPlanBase64) : undefined,
      });
      return reply.send({ success: true, data: result });
    } catch (err: any) {
      if (err instanceof AiServiceUnavailableError) {
        return reply.status(err.statusCode).send({ success: false, error: err.message });
      }
      return reply.status(500).send({ success: false, error: err?.message || 'Vastu analysis failed' });
    }
  });

  // ── User Result History (Isolated per Authenticated User) ───────────────────
  server.get('/api/v1/history/:featureType', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { featureType } = req.params as { featureType: string };
    const { PrismaClient } = await import('@prisma/client');
    const prisma = new PrismaClient();
    const items = await prisma.featureResult.findMany({
      where: { userId: req.user.userId, featureType },
      orderBy: { createdAt: 'desc' },
      take: 20,
    });
    return reply.send({ success: true, data: items });
  });

  // ── Verified Pandit Consultations (Premium-Only Backend Enforced) ───────────
  server.get('/api/v1/pandits', { preHandler: [server.authenticate] }, async (req, reply) => {
    try {
      const pandits = await PanditService.listVerifiedPandits(req.user.userId);
      return reply.send({ success: true, data: pandits });
    } catch (err: any) {
      if (err instanceof PremiumRequiredError) {
        return reply.status(403).send({ success: false, code: err.code, error: err.message });
      }
      return reply.status(500).send({ success: false, error: err?.message || 'Failed to load pandits' });
    }
  });

  server.post('/api/v1/consultations/start', { preHandler: [server.authenticate] }, async (req, reply) => {
    const body = (req.body as any) || {};
    if (!body.panditId) {
      return reply.status(400).send({ success: false, error: 'panditId is required' });
    }
    try {
      const consultation = await PanditService.startConsultation({
        userId: req.user.userId,
        panditId: String(body.panditId),
        channel: body.channel === 'audio_call' ? 'audio_call' : 'chat',
      });
      return reply.send({ success: true, data: consultation });
    } catch (err: any) {
      if (err instanceof PremiumRequiredError) {
        return reply.status(403).send({ success: false, code: err.code, error: err.message });
      }
      return reply.status(400).send({ success: false, error: err?.message || 'Unable to start consultation' });
    }
  });

  server.post('/api/v1/consultations/:id/message', { preHandler: [server.authenticate] }, async (req, reply) => {
    const { id } = req.params as { id: string };
    const body = (req.body as any) || {};
    if (!body.text || typeof body.text !== 'string' || body.text.trim().length === 0) {
      return reply.status(400).send({ success: false, error: 'Message text is required' });
    }
    try {
      const updated = await PanditService.sendConsultationMessage({
        userId: req.user.userId,
        consultationId: id,
        text: body.text,
      });
      return reply.send({ success: true, data: updated });
    } catch (err: any) {
      if (err instanceof PremiumRequiredError) {
        return reply.status(403).send({ success: false, code: err.code, error: err.message });
      }
      return reply.status(400).send({ success: false, error: err?.message || 'Unable to send message' });
    }
  });

  server.get('/api/v1/consultations/me', { preHandler: [server.authenticate] }, async (req, reply) => {
    try {
      const list = await PanditService.listUserConsultations(req.user.userId);
      return reply.send({ success: true, data: list });
    } catch (err: any) {
      if (err instanceof PremiumRequiredError) {
        return reply.status(403).send({ success: false, code: err.code, error: err.message });
      }
      return reply.status(500).send({ success: false, error: err?.message || 'Failed to load consultations' });
    }
  });

  // ── Google Play In-App Billing (IAP), Entitlements & RTDN ───────────────────
  server.get('/api/v1/subscriptions/products', async (_req, reply) => {
    return reply.send({
      success: true,
      products: Object.values(SUBSCRIPTION_PRODUCT_CATALOG),
    });
  });

  server.get('/api/v1/entitlements/me', { preHandler: [server.authenticate] }, async (req, reply) => {
    const status = await IapService.getEntitlementStatus(req.user.userId);
    if (!status) {
      return reply.status(404).send({ success: false, error: 'User not found' });
    }
    return reply.send({ success: true, ...status });
  });

  server.post('/api/v1/iap/verify-purchase', { preHandler: [server.authenticate] }, async (req, reply) => {
    const body = (req.body as any) || {};
    const { packageName, productId, purchaseToken, isSubscription } = body;
    if (!productId || !purchaseToken) {
      return reply.status(400).send({ error: 'productId and purchaseToken are required' });
    }

    const verification = await IapService.processAndRecordPurchase({
      userId: req.user.userId,
      packageName: packageName || 'com.astrozen.astrozen',
      productId,
      purchaseToken,
      isSubscription,
    });

    if (!verification.success) {
      return reply.status(400).send({
        success: false,
        data: verification.data,
        error: verification.data.message,
      });
    }

    return reply.send({ success: true, data: verification.data, user: verification.updatedUser });
  });

  server.post('/api/v1/iap/rtdn', async (req, reply) => {
    try {
      const result = await IapService.handleRtdnNotification(req.body);
      return reply.status(200).send({ success: true, ...result });
    } catch (err: any) {
      return reply.status(400).send({ success: false, error: err?.message || 'Invalid RTDN payload' });
    }
  });

  // ── Realtime Consultations WebSocket (Premium-Only) ─────────────────────────
  server.get('/ws/consultation', {
    websocket: true,
    preValidation: [
      server.authenticate,
      async (req, reply) => {
        try {
          await PanditService.assertActivePaidEntitlement(req.user.userId);
        } catch (err: any) {
          return reply.status(403).send({
            success: false,
            code: 'PREMIUM_REQUIRED',
            error: err?.message || 'Premium subscription required',
          });
        }
      },
    ],
  }, (socket, req) => {
    ConsultationSocketHub.handleConnection(socket, req.user.userId);
  });

  return server;
}
