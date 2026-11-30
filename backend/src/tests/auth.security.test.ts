import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { SignJWT, exportJWK, generateKeyPair, createLocalJWKSet, JWTVerifyGetKey } from 'jose';
import { buildServer } from '../server.js';
import { AuthService } from '../modules/auth/auth.service.js';

describe('Phase 1 — Backend Supabase Auth & Security', async () => {
  const TEST_SUPABASE_URL = 'https://testproject.supabase.co';
  const TEST_ISSUER = `${TEST_SUPABASE_URL}/auth/v1`;

  let privateKey: CryptoKey;
  let localJwks: JWTVerifyGetKey;
  let app: Awaited<ReturnType<typeof buildServer>>;

  // In-memory mock store for AuthService so tests run deterministically without live DB
  const usersBySub = new Map<string, any>();
  let originalSync: typeof AuthService.syncSupabaseUser;
  let originalGetBySub: typeof AuthService.getUserBySupabaseId;
  let originalGetProfile: typeof AuthService.getUserProfile;

  before(async () => {
    const keyPair = await generateKeyPair('ES256');
    privateKey = keyPair.privateKey;
    const jwk = await exportJWK(keyPair.publicKey);
    jwk.kid = 'test-key-1';
    jwk.alg = 'ES256';
    jwk.use = 'sig';

    localJwks = createLocalJWKSet({ keys: [jwk] });

    originalSync = AuthService.syncSupabaseUser;
    originalGetBySub = AuthService.getUserBySupabaseId;
    originalGetProfile = AuthService.getUserProfile;

    AuthService.syncSupabaseUser = async (params) => {
      const existing = usersBySub.get(params.supabaseAuthId);
      if (existing) {
        if (params.email) existing.email = params.email;
        if (params.displayName && params.displayName.trim().length > 0) {
          existing.displayName = params.displayName.trim();
        }
        if (params.zodiacSign && params.zodiacSign.trim().length > 0) {
          existing.zodiacSign = params.zodiacSign.trim();
        }
        return existing;
      }
      const created = {
        id: `app-user-${usersBySub.size + 1}`,
        supabaseAuthId: params.supabaseAuthId,
        email: params.email ?? null,
        displayName: params.displayName?.trim() || 'Cosmic Seeker',
        zodiacSign: params.zodiacSign?.trim() || 'Scorpio',
        walletMinutes: 5,
        walletCoins: 0,
        isSubscribed: false,
        subscriptionTier: 'Free',
      };
      usersBySub.set(params.supabaseAuthId, created);
      return created;
    };

    AuthService.getUserBySupabaseId = async (sub) => {
      return usersBySub.get(sub) ?? null;
    };

    AuthService.getUserProfile = async (userId) => {
      for (const u of usersBySub.values()) {
        if (u.id === userId) return u;
      }
      return null;
    };

    app = await buildServer({
      jwtOptions: {
        supabaseUrl: TEST_SUPABASE_URL,
        jwksResolver: localJwks,
      },
    });
  });

  after(async () => {
    AuthService.syncSupabaseUser = originalSync;
    AuthService.getUserBySupabaseId = originalGetBySub;
    AuthService.getUserProfile = originalGetProfile;
    await app.close();
  });

  async function signTestToken(opts?: {
    sub?: string;
    email?: string;
    exp?: string;
    aud?: string;
    iss?: string;
  }) {
    return new SignJWT({
      email: opts?.email ?? 'seeker@example.com',
      role: 'authenticated',
    })
      .setProtectedHeader({ alg: 'ES256', kid: 'test-key-1' })
      .setSubject(opts?.sub ?? 'supa-uuid-111')
      .setAudience(opts?.aud ?? 'authenticated')
      .setIssuer(opts?.iss ?? TEST_ISSUER)
      .setIssuedAt()
      .setExpirationTime(opts?.exp ?? '1h')
      .sign(privateKey);
  }

  it('rejects legacy insecure login endpoints (404)', async () => {
    const anonRes = await app.inject({ method: 'POST', url: '/api/v1/auth/anonymous' });
    assert.equal(anonRes.statusCode, 404);

    const loginRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/login',
      payload: { identifier: 'attacker@example.com' },
    });
    assert.equal(loginRes.statusCode, 404);
  });

  it('returns 401 when Authorization header is missing', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/users/me' });
    assert.equal(res.statusCode, 401);

    const syncRes = await app.inject({ method: 'POST', url: '/api/v1/auth/sync' });
    assert.equal(syncRes.statusCode, 401);

    const iapRes = await app.inject({
      method: 'POST',
      url: '/api/v1/iap/verify-purchase',
      payload: { productId: 'vip', purchaseToken: 'tok' },
    });
    assert.equal(iapRes.statusCode, 401);

    const palmRes = await app.inject({
      method: 'POST',
      url: '/api/v1/ai/palm-reading',
      payload: {},
    });
    assert.equal(palmRes.statusCode, 401);

    const chatRes = await app.inject({
      method: 'POST',
      url: '/api/v1/ai/astrologer-chat',
      payload: { message: 'Hello' },
    });
    assert.equal(chatRes.statusCode, 401);

    const broadcastRes = await app.inject({
      method: 'POST',
      url: '/api/v1/notifications/daily-horoscope/trigger',
    });
    assert.equal(broadcastRes.statusCode, 403);
  });

  it('returns 401 for malformed or invalid tokens', async () => {
    const malformed = await app.inject({
      method: 'GET',
      url: '/api/v1/users/me',
      headers: { authorization: 'Basic abc123' },
    });
    assert.equal(malformed.statusCode, 401);

    const garbage = await app.inject({
      method: 'GET',
      url: '/api/v1/users/me',
      headers: { authorization: 'Bearer not.a.jwt' },
    });
    assert.equal(garbage.statusCode, 401);

    // Wrong signature
    const wrongKeyPair = await generateKeyPair('ES256');
    const forged = await new SignJWT({ role: 'authenticated' })
      .setProtectedHeader({ alg: 'ES256', kid: 'test-key-1' })
      .setSubject('supa-uuid-111')
      .setAudience('authenticated')
      .setIssuer(TEST_ISSUER)
      .setExpirationTime('1h')
      .sign(wrongKeyPair.privateKey);

    const forgedRes = await app.inject({
      method: 'GET',
      url: '/api/v1/users/me',
      headers: { authorization: `Bearer ${forged}` },
    });
    assert.equal(forgedRes.statusCode, 401);
  });

  it('returns 401 for expired tokens', async () => {
    const expiredToken = await signTestToken({ exp: '-10s' });
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/sync',
      headers: { authorization: `Bearer ${expiredToken}` },
    });
    assert.equal(res.statusCode, 401);
  });

  it('accepts valid Supabase token, syncs idempotently, and ignores body userId spoofing', async () => {
    const token = await signTestToken({
      sub: 'supa-uuid-real',
      email: 'verified@astrozen.app',
    });

    // 1. First sync creates user and ignores spoofed body IDs
    const sync1 = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/sync',
      headers: { authorization: `Bearer ${token}` },
      payload: {
        userId: 'spoofed-admin-id',
        supabaseAuthId: 'spoofed-sub',
        displayName: 'Sarin',
        zodiacSign: 'Aquarius',
      },
    });
    assert.equal(sync1.statusCode, 200);
    const body1 = sync1.json();
    assert.equal(body1.success, true);
    assert.equal(body1.user.supabaseAuthId, 'supa-uuid-real');
    assert.equal(body1.user.email, 'verified@astrozen.app');
    assert.equal(body1.user.displayName, 'Sarin');
    assert.equal(body1.user.walletMinutes, 5);

    // 2. Repeated sync with empty fields does not duplicate or overwrite existing data
    const sync2 = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/sync',
      headers: { authorization: `Bearer ${token}` },
      payload: { displayName: '   ', zodiacSign: '' },
    });
    assert.equal(sync2.statusCode, 200);
    const body2 = sync2.json();
    assert.equal(body2.user.id, body1.user.id);
    assert.equal(body2.user.displayName, 'Sarin');
    assert.equal(body2.user.zodiacSign, 'Aquarius');
    assert.equal(usersBySub.size, 1);

    // 3. Protected route /api/v1/users/me works with valid token
    const meRes = await app.inject({
      method: 'GET',
      url: '/api/v1/users/me',
      headers: { authorization: `Bearer ${token}` },
    });
    assert.equal(meRes.statusCode, 200);
    assert.equal(meRes.json().user.id, body1.user.id);
  });
});
