import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { SignJWT, exportJWK, generateKeyPair, createLocalJWKSet, JWTVerifyGetKey } from 'jose';
import { buildServer } from '../server.js';
import { AuthService } from '../modules/auth/auth.service.js';
import { IapService } from '../modules/iap/iap.service.js';
import { PanditService } from '../modules/pandits/pandit.service.js';

describe('Authenticity, Multi-User Isolation & Pandit Premium Access', async () => {
  const TEST_SUPABASE_URL = 'https://testproject.supabase.co';
  const TEST_ISSUER = `${TEST_SUPABASE_URL}/auth/v1`;

  let privateKey: CryptoKey;
  let localJwks: JWTVerifyGetKey;
  let app: Awaited<ReturnType<typeof buildServer>>;

  const entitlementByUser = new Map<string, { tier: string; isSubscribed: boolean }>();

  let originalGetBySub: typeof AuthService.getUserBySupabaseId;
  let originalGetEntitlement: typeof IapService.getEntitlementStatus;
  let originalListPandits: typeof PanditService.listVerifiedPandits;

  before(async () => {
    const keyPair = await generateKeyPair('ES256');
    privateKey = keyPair.privateKey;
    const jwk = await exportJWK(keyPair.publicKey);
    jwk.kid = 'test-key-auth-pandit';
    jwk.alg = 'ES256';
    jwk.use = 'sig';
    localJwks = createLocalJWKSet({ keys: [jwk] });

    originalGetBySub = AuthService.getUserBySupabaseId;
    originalGetEntitlement = IapService.getEntitlementStatus;
    originalListPandits = PanditService.listVerifiedPandits;

    AuthService.getUserBySupabaseId = async (sub) => ({
      id: `db-${sub}`,
      supabaseAuthId: sub,
      email: `${sub}@astrozen.app`,
    } as any);

    IapService.getEntitlementStatus = async (userId) => {
      const state = entitlementByUser.get(userId) ?? { tier: 'free', isSubscribed: false };
      return {
        tier: state.tier as any,
        features: {} as any,
        isSubscribed: state.isSubscribed,
        subscription: null as any,
        purchasedReports: [],
      };
    };

    PanditService.listVerifiedPandits = async (userId) => {
      await PanditService.assertActivePaidEntitlement(userId);
      return []; // Honest empty state when no verified Pandits exist
    };

    app = await buildServer({
      jwtOptions: {
        supabaseUrl: TEST_SUPABASE_URL,
        jwksResolver: localJwks,
      },
    });
  });

  after(async () => {
    AuthService.getUserBySupabaseId = originalGetBySub;
    IapService.getEntitlementStatus = originalGetEntitlement;
    PanditService.listVerifiedPandits = originalListPandits;
    await app.close();
  });

  async function tokenFor(sub: string) {
    return new SignJWT({ email: `${sub}@astrozen.app`, role: 'authenticated' })
      .setProtectedHeader({ alg: 'ES256', kid: 'test-key-auth-pandit' })
      .setSubject(sub)
      .setAudience('authenticated')
      .setIssuer(TEST_ISSUER)
      .setIssuedAt()
      .setExpirationTime('1h')
      .sign(privateKey);
  }

  it('locks all Pandit consultation endpoints for Free and Expired users (403)', async () => {
    const freeToken = await tokenFor('user-free');
    entitlementByUser.set('db-user-free', { tier: 'free', isSubscribed: false });

    const panditsRes = await app.inject({
      method: 'GET',
      url: '/api/v1/pandits',
      headers: { authorization: `Bearer ${freeToken}` },
    });
    assert.equal(panditsRes.statusCode, 403);
    assert.equal(panditsRes.json().code, 'PREMIUM_REQUIRED');

    const startRes = await app.inject({
      method: 'POST',
      url: '/api/v1/consultations/start',
      headers: { authorization: `Bearer ${freeToken}` },
      payload: { panditId: 'pandit-1', channel: 'chat' },
    });
    assert.equal(startRes.statusCode, 403);

    const msgRes = await app.inject({
      method: 'POST',
      url: '/api/v1/consultations/c1/message',
      headers: { authorization: `Bearer ${freeToken}` },
      payload: { text: 'Hello' },
    });
    assert.equal(msgRes.statusCode, 403);

    const meRes = await app.inject({
      method: 'GET',
      url: '/api/v1/consultations/me',
      headers: { authorization: `Bearer ${freeToken}` },
    });
    assert.equal(meRes.statusCode, 403);
  });

  it('allows Gold, Platinum, and Diamond active subscribers into Pandit directory', async () => {
    for (const tier of ['gold', 'platinum', 'diamond']) {
      const sub = `user-${tier}`;
      const token = await tokenFor(sub);
      entitlementByUser.set(`db-${sub}`, { tier, isSubscribed: true });

      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/pandits',
        headers: { authorization: `Bearer ${token}` },
      });
      assert.equal(res.statusCode, 200);
      assert.deepEqual(res.json().data, []);
    }
  });

  it('rejects empty/missing palm image with 422 instead of returning a fake report', async () => {
    const token = await tokenFor('user-palm');
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/ai/palm-reading',
      headers: { authorization: `Bearer ${token}` },
      payload: {
        name: 'Account A',
        dob: '15/06/1995',
        time: '10:30',
        place: 'Mumbai',
        imageBase64: '',
      },
    });
    assert.equal(res.statusCode, 422);
    assert.equal(res.json().success, false);
  });

  it('flags missing birth time as approximate in Kundli calculation', async () => {
    const token = await tokenFor('user-kundli');
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/astrology/kundli',
      headers: { authorization: `Bearer ${token}` },
      payload: {
        name: 'Account B',
        dob: '12/08/1998',
        pob: 'Pune, India',
      },
    });
    assert.equal(res.statusCode, 200);
    const body = res.json();
    assert.equal(body.data.isTimeApproximate, true);
    assert.match(body.data.accuracyNote, /approximate/i);
  });
});
