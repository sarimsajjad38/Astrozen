import fp from 'fastify-plugin';
import { FastifyReply, FastifyRequest } from 'fastify';
import {
  createRemoteJWKSet,
  decodeProtectedHeader,
  jwtVerify,
  JWTPayload,
  JWTVerifyGetKey,
} from 'jose';
import { env } from '../config/env.js';
import { AuthService } from '../modules/auth/auth.service.js';

export interface AuthenticatedIdentity {
  supabaseUserId: string;
  userId: string;
  email?: string;
  role: string;
}

declare module 'fastify' {
  interface FastifyInstance {
    authenticate: (request: FastifyRequest, reply: FastifyReply) => Promise<void>;
    authenticateTokenOnly: (request: FastifyRequest, reply: FastifyReply) => Promise<void>;
  }
  interface FastifyRequest {
    authUser: AuthenticatedIdentity;
    user: {
      userId: string;
      supabaseUserId: string;
      email?: string;
      role: string;
    };
  }
}

export interface JwtVerificationOptions {
  supabaseUrl?: string;
  jwtSecret?: string;
  jwksResolver?: JWTVerifyGetKey;
}

let cachedJwksUrl: string | null = null;
let cachedJwks: ReturnType<typeof createRemoteJWKSet> | null = null;

function getJwks(supabaseUrl: string, explicitJwksUrl?: string) {
  const jwksUrl =
    explicitJwksUrl && explicitJwksUrl.trim().length > 0
      ? explicitJwksUrl.trim()
      : `${supabaseUrl}/auth/v1/.well-known/jwks.json`;
  if (cachedJwks && cachedJwksUrl === jwksUrl) {
    return cachedJwks;
  }
  cachedJwksUrl = jwksUrl;
  cachedJwks = createRemoteJWKSet(new URL(jwksUrl));
  return cachedJwks;
}

export async function verifySupabaseAccessToken(
  token: string,
  options?: JwtVerificationOptions
): Promise<JWTPayload> {
  const header = decodeProtectedHeader(token);
  const alg = header.alg;

  if (!alg || alg.toLowerCase() === 'none') {
    throw new Error('Unsupported or missing JWT algorithm');
  }

  const supabaseUrl = (options?.supabaseUrl ?? env.SUPABASE_URL).trim().replace(/\/+$/, '');
  const jwtSecret = (options?.jwtSecret ?? env.SUPABASE_JWT_SECRET).trim();
  const expectedIssuer = supabaseUrl ? `${supabaseUrl}/auth/v1` : undefined;

  if (alg === 'HS256') {
    if (!jwtSecret) {
      throw new Error('HS256 token received but SUPABASE_JWT_SECRET is not configured');
    }
    const secretKey = new TextEncoder().encode(jwtSecret);
    const { payload } = await jwtVerify(token, secretKey, {
      algorithms: ['HS256'],
      audience: 'authenticated',
      ...(expectedIssuer ? { issuer: expectedIssuer } : {}),
    });
    if (!payload.sub || typeof payload.sub !== 'string') {
      throw new Error('Token missing subject (sub)');
    }
    return payload;
  }

  if (['RS256', 'ES256', 'EdDSA'].includes(alg)) {
    if (!supabaseUrl && !options?.jwksResolver) {
      throw new Error('Asymmetric token received but SUPABASE_URL is not configured');
    }
    const jwks = options?.jwksResolver ?? getJwks(supabaseUrl, env.SUPABASE_JWKS_URL);
    const { payload } = await jwtVerify(token, jwks, {
      algorithms: [alg],
      audience: 'authenticated',
      ...(expectedIssuer ? { issuer: expectedIssuer } : {}),
    });
    if (!payload.sub || typeof payload.sub !== 'string') {
      throw new Error('Token missing subject (sub)');
    }
    return payload;
  }

  throw new Error(`Unsupported JWT algorithm: ${alg}`);
}

export function extractBearerToken(authHeader?: string): string | null {
  if (!authHeader || typeof authHeader !== 'string') return null;
  const parts = authHeader.trim().split(/\s+/);
  if (parts.length !== 2 || parts[0].toLowerCase() !== 'bearer') {
    return null;
  }
  const token = parts[1].trim();
  return token.length > 0 ? token : null;
}

export interface AuthPluginOptions {
  jwtOptions?: JwtVerificationOptions;
}

export default fp<AuthPluginOptions>(async (fastify, opts) => {
  const verifyAndAttach = async (
    request: FastifyRequest,
    reply: FastifyReply,
    requireSyncedProfile: boolean
  ) => {
    const token = extractBearerToken(request.headers.authorization);
    if (!token) {
      return reply.status(401).send({
        success: false,
        error: 'Unauthorized',
        message: 'Missing or malformed Authorization Bearer token',
      });
    }

    try {
      const payload = await verifySupabaseAccessToken(token, opts?.jwtOptions);
      const supabaseUserId = payload.sub!;
      const email = typeof payload.email === 'string' ? payload.email : undefined;
      const role = typeof payload.role === 'string' ? payload.role : 'authenticated';

      let appUserId = supabaseUserId;

      if (requireSyncedProfile) {
        const dbUser = await AuthService.getUserBySupabaseId(supabaseUserId);
        if (!dbUser) {
          return reply.status(401).send({
            success: false,
            error: 'ProfileNotSynced',
            message: 'User profile not synchronized. Call /api/v1/auth/sync first.',
          });
        }
        appUserId = dbUser.id;
      }

      const identity: AuthenticatedIdentity = {
        supabaseUserId,
        userId: appUserId,
        email,
        role,
      };

      request.authUser = identity;
      request.user = identity;
    } catch (err: any) {
      request.log?.warn({ reason: err?.message }, 'Supabase JWT verification failed');
      return reply.status(401).send({
        success: false,
        error: 'Unauthorized',
        message: 'Invalid, expired, or unverified authentication token',
      });
    }
  };

  fastify.decorate('authenticateTokenOnly', async (request: FastifyRequest, reply: FastifyReply) => {
    await verifyAndAttach(request, reply, false);
  });

  fastify.decorate('authenticate', async (request: FastifyRequest, reply: FastifyReply) => {
    await verifyAndAttach(request, reply, true);
  });
});
