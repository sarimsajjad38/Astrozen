-- Row Level Security (RLS) for user-isolated feature results, AI conversations,
-- palm readings, kundli profiles, consultations, and verified pandits.

ALTER TABLE "feature_results" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "ai_conversation_messages" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "verified_pandits" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "palm_readings" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "kundli_profiles" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "consultations" ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users read own feature results" ON "feature_results";
CREATE POLICY "Users read own feature results"
  ON "feature_results"
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM "users" u
      WHERE u."id" = "feature_results"."userId"
        AND u."supabaseAuthId" = auth.uid()::text
    )
  );

DROP POLICY IF EXISTS "Users read own AI messages" ON "ai_conversation_messages";
CREATE POLICY "Users read own AI messages"
  ON "ai_conversation_messages"
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM "users" u
      WHERE u."id" = "ai_conversation_messages"."userId"
        AND u."supabaseAuthId" = auth.uid()::text
    )
  );

DROP POLICY IF EXISTS "Users read own palm readings" ON "palm_readings";
CREATE POLICY "Users read own palm readings"
  ON "palm_readings"
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM "users" u
      WHERE u."id" = "palm_readings"."userId"
        AND u."supabaseAuthId" = auth.uid()::text
    )
  );

DROP POLICY IF EXISTS "Users read own kundli profiles" ON "kundli_profiles";
CREATE POLICY "Users read own kundli profiles"
  ON "kundli_profiles"
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM "users" u
      WHERE u."id" = "kundli_profiles"."userId"
        AND u."supabaseAuthId" = auth.uid()::text
    )
  );

DROP POLICY IF EXISTS "Users read own consultations" ON "consultations";
CREATE POLICY "Users read own consultations"
  ON "consultations"
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM "users" u
      WHERE u."id" = "consultations"."userId"
        AND u."supabaseAuthId" = auth.uid()::text
    )
  );

DROP POLICY IF EXISTS "Read only verified pandits" ON "verified_pandits";
CREATE POLICY "Read only verified pandits"
  ON "verified_pandits"
  FOR SELECT
  USING ("isVerified" = true);
