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
import { AiAstrologyService } from './modules/ai/ai.service.js';
import { IapService } from './modules/iap/iap.service.js';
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
  server.post('/api/v1/astrology/kundli', async (req, reply) => {
    const body = (req.body as any) || {};
    const { name, dob, tob, pob, lat, lon } = body;
    if (!dob) {
      return reply.status(400).send({ error: 'Date of birth (dob) is required (DD/MM/YYYY)' });
    }
    const result = VedicAstronomyEngine.calculateKundli(
      name || 'Cosmic Seeker',
      dob,
      tob || '12:00',
      pob || 'New Delhi, India',
      lat || 28.6139,
      lon || 77.2090
    );
    return reply.send({ success: true, data: result });
  });

  server.post('/api/v1/astrology/matching', async (req, reply) => {
    const body = (req.body as any) || {};
    const { boyDob, girlDob } = body;
    if (!boyDob || !girlDob) {
      return reply.status(400).send({ error: 'Both boyDob and girlDob are required (DD/MM/YYYY)' });
    }
    const result = VedicAstronomyEngine.calculateGunMilan(boyDob, girlDob);
    return reply.send({ success: true, data: result });
  });

  // ── Gemini AI Services ──────────────────────────────────────────────────────
  server.post('/api/v1/ai/palm-reading', {
    preHandler: [server.authenticate],
    config: { rateLimit: { max: 10, timeWindow: '1 minute' } },
  }, async (req, reply) => {
    const body = (req.body as any) || {};
    const { name, dob, time, place, imageBase64, handSide } = body;
    const reading = await AiAstrologyService.generateRoyalReading({
      name: name || 'Cosmic Seeker',
      dob: dob || '15/06/1995',
      time: time || '12:00 PM',
      place: place || 'New Delhi, India',
      imageBase64,
      handSide: handSide || 'Right Hand',
    });
    return reply.send({ success: true, data: reading });
  });

  server.post('/api/v1/ai/astrologer-chat', {
    preHandler: [server.authenticate],
    config: { rateLimit: { max: 30, timeWindow: '1 minute' } },
  }, async (req, reply) => {
    const body = (req.body as any) || {};
    const { expertName, expertSpec, message, history } = body;
    if (!message) {
      return reply.status(400).send({ error: 'Message text is required' });
    }
    const answer = await AiAstrologyService.chatWithAstrologer({
      expertName: expertName || 'Acharya Suresh Kumar',
      expertSpec: expertSpec || 'Vedic Astrology & Palmistry',
      message,
      history: history || [],
    });
    return reply.send({ success: true, reply: answer });
  });

  // ── Google Play In-App Billing (IAP) ─────────────────────────────────────────
  server.post('/api/v1/iap/verify-purchase', { preHandler: [server.authenticate] }, async (req, reply) => {
    const body = (req.body as any) || {};
    const { packageName, productId, purchaseToken, isSubscription } = body;
    if (!productId || !purchaseToken) {
      return reply.status(400).send({ error: 'productId and purchaseToken are required' });
    }

    const verification = await IapService.processAndRecordPurchase({
      userId: req.user.userId,
      packageName: packageName || 'com.example.astrozen',
      productId,
      purchaseToken,
      isSubscription: isSubscription ?? false,
    });

    return reply.send({ success: verification.success, data: verification.data, user: verification.updatedUser });
  });

  // ── Realtime Consultations WebSocket ────────────────────────────────────────
  server.get('/ws/consultation', { websocket: true, preValidation: [server.authenticate] }, (socket, req) => {
    ConsultationSocketHub.handleConnection(socket, req.user.userId);
  });

  return server;
}
