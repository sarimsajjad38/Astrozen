import dotenv from 'dotenv';
import { z } from 'zod';

dotenv.config();

const envSchema = z.object({
  PORT: z.coerce.number().default(4000),
  HOST: z.string().default('0.0.0.0'),
  NODE_ENV: z.enum(['development', 'production', 'test']).default('development'),
  DATABASE_URL: z.string().min(1, 'DATABASE_URL is required'),
  DIRECT_URL: z.string().optional(),
  SUPABASE_URL: z
    .string()
    .optional()
    .default('')
    .transform((v) => v.trim().replace(/\/+$/, '')),
  SUPABASE_JWKS_URL: z
    .string()
    .optional()
    .default('')
    .transform((v) => v.trim()),
  SUPABASE_JWT_SECRET: z.string().optional().default(''),
  GEMINI_API_KEY: z.string().optional().default(''),
  GOOGLE_PLAY_SERVICE_ACCOUNT_EMAIL: z.string().optional().default(''),
  GOOGLE_PLAY_PRIVATE_KEY: z.string().optional().default(''),
  GOOGLE_PLAY_PACKAGE_NAME: z.string().default('com.example.astrozen'),
  INTERNAL_CRON_SECRET: z.string().optional().default(''),
});

const parsed = envSchema.safeParse(process.env);

if (!parsed.success) {
  console.error('Invalid environment configuration:', parsed.error.flatten().fieldErrors);
  process.exit(1);
}

export const env = parsed.data;

if (env.NODE_ENV === 'production' && !env.SUPABASE_URL && !env.SUPABASE_JWT_SECRET) {
  console.error(
    'Security Error: Either SUPABASE_URL (for JWKS) or SUPABASE_JWT_SECRET must be configured in production.'
  );
  process.exit(1);
}
