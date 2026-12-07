-- Row Level Security (RLS) policies for AstroZen monetization & entitlement tables.
-- Users can ONLY read their own records; ONLY trusted backend (service_role) can write.

ALTER TABLE "subscription_products" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "user_subscriptions" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "user_entitlements" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "payment_events" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "purchased_reports" ENABLE ROW LEVEL SECURITY;

-- subscription_products: public read for active catalog, backend-only write
DROP POLICY IF EXISTS "Allow read active subscription products" ON "subscription_products";
CREATE POLICY "Allow read active subscription products"
  ON "subscription_products"
  FOR SELECT
  USING ("isActive" = true);

-- user_subscriptions: user can read only their own subscriptions
DROP POLICY IF EXISTS "Users read own subscriptions" ON "user_subscriptions";
CREATE POLICY "Users read own subscriptions"
  ON "user_subscriptions"
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM "users" u
      WHERE u."id" = "user_subscriptions"."userId"
        AND u."supabaseAuthId" = auth.uid()::text
    )
  );

-- user_entitlements: user can read only their own entitlement
DROP POLICY IF EXISTS "Users read own entitlements" ON "user_entitlements";
CREATE POLICY "Users read own entitlements"
  ON "user_entitlements"
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM "users" u
      WHERE u."id" = "user_entitlements"."userId"
        AND u."supabaseAuthId" = auth.uid()::text
    )
  );

-- purchased_reports: user can read only their own verified reports
DROP POLICY IF EXISTS "Users read own purchased reports" ON "purchased_reports";
CREATE POLICY "Users read own purchased reports"
  ON "purchased_reports"
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM "users" u
      WHERE u."id" = "purchased_reports"."userId"
        AND u."supabaseAuthId" = auth.uid()::text
    )
  );

-- payment_events: backend-only audit log (no direct client SELECT/INSERT/UPDATE/DELETE)
DROP POLICY IF EXISTS "Deny client access to payment events" ON "payment_events";
CREATE POLICY "Deny client access to payment events"
  ON "payment_events"
  FOR ALL
  USING (false);
