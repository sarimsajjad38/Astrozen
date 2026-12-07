import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { SignJWT, exportJWK, generateKeyPair, createLocalJWKSet, JWTVerifyGetKey } from 'jose';
import { buildServer } from '../server.js';
import { AuthService } from '../modules/auth/auth.service.js';
import { GooglePlayValidator } from '../modules/iap/google-play.validator.js';
import { getFeaturesForTier, SUBSCRIPTION_PRODUCT_CATALOG, REPORT_PRODUCT_IDS } from '../modules/iap/entitlements.js';

describe('Google Play Billing, Entitlements & Security', async () => {
  const TEST_SUPABASE_URL = 'https://testproject.supabase.co';
  const TEST_ISSUER = `${TEST_SUPABASE_URL}/auth/v1`;

  let privateKey: CryptoKey;
  let localJwks: JWTVerifyGetKey;
  let app: Awaited<ReturnType<typeof buildServer>>;

  let originalGetBySub: typeof AuthService.getUserBySupabaseId;

  before(async () => {
    const keyPair = await generateKeyPair('ES256');
    privateKey = keyPair.privateKey;
    const jwk = await exportJWK(keyPair.publicKey);
    jwk.kid = 'test-key-iap';
    jwk.alg = 'ES256';
    jwk.use = 'sig';
    localJwks = createLocalJWKSet({ keys: [jwk] });

    originalGetBySub = AuthService.getUserBySupabaseId;
    AuthService.getUserBySupabaseId = async (sub) => ({
      id: `user-${sub}`,
      supabaseAuthId: sub,
      email: 'buyer@astrozen.app',
    } as any);

    app = await buildServer({
      jwtOptions: {
        supabaseUrl: TEST_SUPABASE_URL,
        jwksResolver: localJwks,
      },
    });
  });

  after(async () => {
    AuthService.getUserBySupabaseId = originalGetBySub;
    await app.close();
  });

  async function signUserToken(sub = 'supa-buyer-1') {
    return new SignJWT({ email: 'buyer@astrozen.app', role: 'authenticated' })
      .setProtectedHeader({ alg: 'ES256', kid: 'test-key-iap' })
      .setSubject(sub)
      .setAudience('authenticated')
      .setIssuer(TEST_ISSUER)
      .setIssuedAt()
      .setExpirationTime('1h')
      .sign(privateKey);
  }

  it('defines exact Gold, Platinum, Diamond & Report product IDs', () => {
    const subIds = Object.keys(SUBSCRIPTION_PRODUCT_CATALOG);
    assert.deepEqual(subIds.sort(), [
      'astrozen_diamond_monthly',
      'astrozen_diamond_yearly',
      'astrozen_gold_monthly',
      'astrozen_gold_yearly',
      'astrozen_platinum_monthly',
      'astrozen_platinum_yearly',
    ]);
    assert.deepEqual([...REPORT_PRODUCT_IDS].sort(), [
      'career_astrology_report',
      'kundli_compatibility_report',
      'kundli_detailed_report',
      'personalised_astrology_report',
    ]);
  });

  it('maps tier entitlements properly from free to diamond', () => {
    const free = getFeaturesForTier('free');
    const gold = getFeaturesForTier('gold');
    const plat = getFeaturesForTier('platinum');
    const diam = getFeaturesForTier('diamond');

    assert.equal(free.dailyHoroscope, true);
    assert.equal(free.weeklyHoroscope, false);
    assert.equal(gold.weeklyHoroscope, true);
    assert.equal(gold.advancedKundli, false);
    assert.equal(plat.advancedKundli, true);
    assert.equal(plat.compatibilityAnalysis, true);
    assert.equal(plat.exclusiveReports, false);
    assert.equal(diam.exclusiveReports, true);
    assert.equal(diam.priorityAi, true);
  });

  it('rejects unknown product IDs and fails closed when Play credentials are missing', async () => {
    const token = await signUserToken();

    const unknownRes = await app.inject({
      method: 'POST',
      url: '/api/v1/iap/verify-purchase',
      headers: { authorization: `Bearer ${token}` },
      payload: {
        productId: 'fake_unlimited_hack',
        purchaseToken: 'tok-123',
        isSubscription: true,
      },
    });
    assert.equal(unknownRes.statusCode, 400);
    assert.equal(unknownRes.json().success, false);

    // Known product without Google Play service account fails closed
    const result = await GooglePlayValidator.verifyPurchase({
      packageName: 'com.astrozen.astrozen',
      productId: 'astrozen_gold_monthly',
      purchaseToken: 'tok-123',
      isSubscription: true,
    });
    assert.equal(result.isValid, false);
  });
});
