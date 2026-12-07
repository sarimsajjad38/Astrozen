import crypto from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { env } from '../../config/env.js';

export class AiServiceUnavailableError extends Error {
  public readonly statusCode = 503;
  constructor(message = 'AI service is currently unavailable. Please try again shortly.') {
    super(message);
    this.name = 'AiServiceUnavailableError';
  }
}

export class InvalidPalmImageError extends Error {
  public readonly statusCode = 422;
  constructor(message = 'The uploaded image does not clearly show a human palm. Please upload a clear, well-lit palm photo.') {
    super(message);
    this.name = 'InvalidPalmImageError';
  }
}

export interface RoyalPalmReadingResponse {
  isValidPalm: boolean;
  clarityNote: string;
  handSide: string;
  name: string;
  dob: string;
  time: string;
  place: string;
  palmShape?: string;
  rashi: string;
  lagna: string;
  nakshatra: string;
  personalityStrengths: string[];
  careerSummary: string;
  careerGrowthYears: string;
  loveNature: string;
  idealPartner: string;
  marriageAgeRange: string;
  marriageLifeOutlook: string;
  wealthBuildingOutlook: string;
  palmLineInsights: Record<string, string>;
  luckyNumber: string;
  luckyColour: string;
  luckyDay: string;
  luckyGemstone: string;
  hinglishReading: string;
  provider: string;
  modelVersion: string;
}

export interface PersonalizedHoroscopeResult {
  sign: string;
  period: string;
  date: string;
  title: string;
  notificationSnippet: string;
  overview: string;
  careerFinance: string;
  loveRelationship: string;
  healthWellness: string;
  personalGrowth: string;
  luckyColor: string;
  luckyNumber: string;
  luckyTime: string;
  luckyGemstone: string;
  cosmicMantra: string;
  disclaimer: string;
  provider: string;
  modelVersion: string;
}

export type DailyHoroscopeResult = PersonalizedHoroscopeResult;

export interface VastuAnalysisResult {
  vastuScore: number;
  summary: string;
  traditionalRecommendations: string[];
  scientificAndPracticalNotes: string[];
  missingInformation: string[];
  floorPlanObservation?: string;
  provider: string;
  modelVersion: string;
}

const GEMINI_MODELS = [
  'gemini-3-flash-preview',
  'gemini-3.1-flash-lite-preview',
  'gemini-flash-latest',
];

export class AiAstrologyService {
  private static prisma = new PrismaClient();

  private static requireApiKey(): string {
    const apiKey = env.GEMINI_API_KEY?.trim();
    if (!apiKey) {
      throw new AiServiceUnavailableError(
        'GEMINI_API_KEY is not configured on the backend.'
      );
    }
    return apiKey;
  }

  private static hashInput(input: unknown): string {
    return crypto
      .createHash('sha256')
      .update(JSON.stringify(input))
      .digest('hex');
  }

  private static async callGeminiJson(
    parts: any[],
    temperature = 0.7
  ): Promise<{ json: any; model: string }> {
    const apiKey = this.requireApiKey();
    let lastError = 'Gemini request failed';

    for (const model of GEMINI_MODELS) {
      try {
        const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey}`;
        const response = await fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents: [{ parts }],
            generationConfig: {
              temperature,
              response_mime_type: 'application/json',
            },
          }),
        });

        if (response.ok) {
          const data = (await response.json()) as any;
          const text = data?.candidates?.[0]?.content?.parts?.[0]?.text;
          if (text) {
            const cleanJson = text
              .replace(/```json/g, '')
              .replace(/```/g, '')
              .trim();
            return { json: JSON.parse(cleanJson), model };
          }
        } else {
          lastError = `Gemini ${model} returned HTTP ${response.status}`;
        }
      } catch (err: any) {
        lastError = err?.message || `Gemini ${model} error`;
      }
    }

    throw new AiServiceUnavailableError(
      `AI analysis could not be completed (${lastError}). Please retry.`
    );
  }

  /**
   * Genuine Vision AI Palm Reading:
   * - Validates image presence & palm visibility
   * - Rejects non-palm / blurry images
   * - Stores user-specific reading in PostgreSQL (`palm_readings` + `feature_results`)
   */
  public static async generateRoyalReading(params: {
    userId: string;
    name: string;
    dob: string;
    time: string;
    place: string;
    imageBase64?: string;
    handSide?: string;
  }): Promise<RoyalPalmReadingResponse> {
    const cleanBase64 = (params.imageBase64 || '').replace(
      /^data:image\/[a-zA-Z0-9+.-]+;base64,/,
      ''
    );

    if (cleanBase64.length < 100) {
      throw new InvalidPalmImageError(
        'A clear palm photograph is required for palm reading analysis.'
      );
    }

    const handLabel = params.handSide || 'Right Hand';
    const imageHash = this.hashInput({
      imageSha: crypto.createHash('sha256').update(cleanBase64).digest('hex'),
      handLabel,
      dob: params.dob,
      time: params.time,
      place: params.place,
    });

    // Return cached reading ONLY if exact same user, image, handSide, and birth details
    const cached = await this.prisma.featureResult.findFirst({
      where: {
        userId: params.userId,
        featureType: 'palm_reading',
        inputHash: imageHash,
        status: 'completed',
      },
      orderBy: { createdAt: 'desc' },
    });

    if (cached && cached.resultContent && typeof cached.resultContent === 'object') {
      return cached.resultContent as unknown as RoyalPalmReadingResponse;
    }

    const prompt = `
You are an expert Vedic palmist and astrologer. Inspect the attached photograph carefully.

STEP 1 — IMAGE VALIDATION:
Determine if this image clearly shows an open human palm (${handLabel}) with sufficient lighting and focus to inspect palm lines.
- If this is NOT a human palm (e.g., face, wall, object, blank/dark image) OR is far too blurry/obscured to see any palm lines, set "isValidPalm": false and explain why in "rejectionReason".
- Do NOT fabricate or guess lines that are not visible! If a specific line (such as Fate Line) is faint or not clearly visible in the photo, explicitly state that it is faint or not clearly visible in this photo.

STEP 2 — GENUINE PALM + VEDIC ANALYSIS (only if isValidPalm is true):
User Birth Info: Name="${params.name}", DOB="${params.dob}", Time="${params.time}", Place="${params.place}", Hand="${handLabel}".
Keep everything respectful, encouraging, and grounded in what is actually visible. Do not predict illness, accidents, or death. Write insights in clear Hinglish.

Return strictly valid JSON:
{
  "isValidPalm": true,
  "rejectionReason": "",
  "clarityNote": "Brief honest assessment of photo lighting/focus and which lines are clearly visible vs faint",
  "palmShape": "Observed palm/finger proportion (e.g. Earth/Air/Fire/Water palm)",
  "rashi": "Moon sign in Hinglish based on birth details (or 'Birth time/place needed for exact Rashi' if incomplete)",
  "lagna": "Ascendant (or note if birth time is missing/approximate)",
  "nakshatra": "Nakshatra name",
  "personalityStrengths": ["Strength 1", "Strength 2", "Strength 3"],
  "careerSummary": "Career guidance in Hinglish referencing observed Head/Fate lines",
  "careerGrowthYears": "Growth outlook",
  "loveNature": "Relationship tendencies referencing observed Heart line",
  "idealPartner": "Partner compatibility outlook",
  "marriageAgeRange": "General timeframe",
  "marriageLifeOutlook": "Married life outlook in Hinglish",
  "wealthBuildingOutlook": "Financial outlook in Hinglish",
  "palmLineInsights": {
    "Life Line": "Specific observation from this photo (or state if obscured)",
    "Heart Line": "Specific observation from this photo (or state if obscured)",
    "Head Line": "Specific observation from this photo (or state if obscured)",
    "Fate Line": "Specific observation from this photo (or state if faint/not visible)",
    "Visible Mounts": "Observation of Venus/Jupiter/Apollo/Moon mounts visible"
  },
  "luckyNumber": "Number",
  "luckyColour": "Color",
  "luckyDay": "Day",
  "luckyGemstone": "Gemstone",
  "hinglishReading": "Personalized 2-3 paragraph Hinglish summary referencing specific visual traits of THIS palm photo"
}
`;

    const parts = [
      { text: prompt },
      {
        inline_data: {
          mime_type: 'image/jpeg',
          data: cleanBase64,
        },
      },
    ];

    const { json: parsed, model } = await this.callGeminiJson(parts, 0.5);

    if (parsed.isValidPalm === false) {
      throw new InvalidPalmImageError(
        parsed.rejectionReason ||
          'Palm lines are not clearly visible in this photo. Please retake in bright light with your palm open.'
      );
    }

    const reading: RoyalPalmReadingResponse = {
      isValidPalm: true,
      clarityNote: parsed.clarityNote || 'Palm lines inspected from uploaded image.',
      handSide: handLabel,
      name: params.name,
      dob: params.dob,
      time: params.time,
      place: params.place,
      palmShape: parsed.palmShape,
      rashi: parsed.rashi || 'Based on provided birth details',
      lagna: parsed.lagna || 'Based on provided birth details',
      nakshatra: parsed.nakshatra || 'Based on provided birth details',
      personalityStrengths: Array.isArray(parsed.personalityStrengths)
        ? parsed.personalityStrengths.map(String)
        : [],
      careerSummary: String(parsed.careerSummary || ''),
      careerGrowthYears: String(parsed.careerGrowthYears || ''),
      loveNature: String(parsed.loveNature || ''),
      idealPartner: String(parsed.idealPartner || ''),
      marriageAgeRange: String(parsed.marriageAgeRange || ''),
      marriageLifeOutlook: String(parsed.marriageLifeOutlook || ''),
      wealthBuildingOutlook: String(parsed.wealthBuildingOutlook || ''),
      palmLineInsights:
        parsed.palmLineInsights && typeof parsed.palmLineInsights === 'object'
          ? Object.fromEntries(
              Object.entries(parsed.palmLineInsights).map(([k, v]) => [k, String(v)])
            )
          : {},
      luckyNumber: String(parsed.luckyNumber || ''),
      luckyColour: String(parsed.luckyColour || ''),
      luckyDay: String(parsed.luckyDay || ''),
      luckyGemstone: String(parsed.luckyGemstone || ''),
      hinglishReading: String(parsed.hinglishReading || ''),
      provider: 'gemini',
      modelVersion: model,
    };

    // Store privately per authenticated user (no public image URL)
    await this.prisma.$transaction(async (tx) => {
      await tx.palmReading.create({
        data: {
          userId: params.userId,
          imageUrl: null, // Never expose private palm photo via public URL
          step1Text: reading as any,
          step2Chart: {
            handSide: handLabel,
            clarityNote: reading.clarityNote,
            palmShape: reading.palmShape,
            modelVersion: model,
          },
        },
      });

      await tx.featureResult.create({
        data: {
          userId: params.userId,
          featureType: 'palm_reading',
          inputHash: imageHash,
          inputSummary: {
            handSide: handLabel,
            dob: params.dob,
            time: params.time,
            place: params.place,
          },
          resultContent: reading as any,
          provider: 'gemini',
          modelVersion: model,
          status: 'completed',
        },
      });
    });

    return reading;
  }

  /**
   * Context-aware AI Astrologer chat with per-user isolated conversation history
   * and optional verified Kundli context. Never returns canned fallback replies.
   */
  public static async chatWithAstrologer(params: {
    userId: string;
    expertId: string;
    expertName: string;
    expertSpec: string;
    message: string;
  }): Promise<string> {
    const apiKey = this.requireApiKey();

    // Load only THIS user's isolated conversation history and latest Kundli
    const [recentHistory, latestKundli, user] = await Promise.all([
      this.prisma.aiConversationMessage.findMany({
        where: { userId: params.userId, expertId: params.expertId },
        orderBy: { createdAt: 'desc' },
        take: 10,
      }),
      this.prisma.kundliProfile.findFirst({
        where: { userId: params.userId },
        orderBy: { createdAt: 'desc' },
      }),
      this.prisma.user.findUnique({ where: { id: params.userId } }),
    ]);

    const orderedHistory = recentHistory.reverse().map((m) => ({
      role: m.role === 'model' ? ('model' as const) : ('user' as const),
      parts: [{ text: m.content }],
    }));

    const kundliContext = latestKundli
      ? `Verified User Kundli Context: Name=${latestKundli.personName}, DOB=${latestKundli.dob}, TOB=${latestKundli.tob}, POB=${latestKundli.pob}, Rashi=${latestKundli.rashi}, Lagna=${latestKundli.lagna}, Nakshatra=${latestKundli.nakshatra}.`
      : `User has not saved a Kundli chart yet (Zodiac on profile: ${user?.zodiacSign || 'Not provided'}).`;

    const personaPrompt = `
You are ${params.expertName}, an AI Vedic astrology assistant specializing in ${params.expertSpec}.
${kundliContext}

STRICT RULES:
1. Answer the user's ACTUAL question directly and thoughtfully in respectful Hinglish.
2. Only cite planetary positions or Kundli details from the Verified User Kundli Context above. If birth details are missing, politely say so and give general Vedic principles without fabricating a birth chart.
3. Disclose uncertainty clearly — never present astrological speculation as guaranteed fact.
4. Do not predict death, terminal illness, or accidents.
5. Keep responses concise (2-3 paragraphs).
`;

    const contents = [
      { role: 'user', parts: [{ text: personaPrompt }] },
      {
        role: 'model',
        parts: [
          {
            text: `Pranam! Main ${params.expertName} hoon. Aapka prashna sunne ke liye taiyar hoon.`,
          },
        ],
      },
      ...orderedHistory,
      { role: 'user', parts: [{ text: params.message }] },
    ];

    let lastError = 'AI request failed';
    for (const model of GEMINI_MODELS) {
      try {
        const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey}`;
        const response = await fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents,
            generationConfig: { temperature: 0.75, maxOutputTokens: 600 },
          }),
        });

        if (response.ok) {
          const data = (await response.json()) as any;
          const reply = data?.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
          if (reply) {
            await this.prisma.aiConversationMessage.createMany({
              data: [
                {
                  userId: params.userId,
                  expertId: params.expertId,
                  role: 'user',
                  content: params.message,
                },
                {
                  userId: params.userId,
                  expertId: params.expertId,
                  role: 'model',
                  content: reply,
                },
              ],
            });
            return reply;
          }
        } else {
          lastError = `HTTP ${response.status}`;
        }
      } catch (err: any) {
        lastError = err?.message || 'Network error';
      }
    }

    throw new AiServiceUnavailableError(
      `AI astrologer is temporarily unavailable (${lastError}). Please retry.`
    );
  }

  /**
   * Generates a personalised Daily, Weekly, or Monthly horoscope using Gemini AI
   * and user-specific context. Never returns static/shared boilerplate.
   */
  public static async generateDailyHoroscope(params: {
    userId?: string;
    zodiacSign: string;
    period?: string;
    name?: string;
    date?: string;
    interests?: string[];
  }): Promise<PersonalizedHoroscopeResult> {
    const sign = params.zodiacSign || 'Scorpio';
    const period = params.period || 'Today';
    const now = new Date();
    const dateStr = params.date || now.toISOString().split('T')[0];

    let birthContext = '';
    let seekerName = params.name || 'Cosmic Seeker';

    if (params.userId) {
      const [user, kundli] = await Promise.all([
        this.prisma.user.findUnique({ where: { id: params.userId } }),
        this.prisma.kundliProfile.findFirst({
          where: { userId: params.userId },
          orderBy: { createdAt: 'desc' },
        }),
      ]);
      if (user?.displayName) seekerName = user.displayName;
      if (kundli) {
        birthContext = `User Birth Context: Rashi=${kundli.rashi}, Lagna=${kundli.lagna}, Nakshatra=${kundli.nakshatra}, DOB=${kundli.dob}.`;
      }
    }

    const periodKey =
      period.toLowerCase().includes('week')
        ? `${now.getUTCFullYear()}-W${Math.ceil(now.getUTCDate() / 7)}-${now.getUTCMonth() + 1}`
        : period.toLowerCase().includes('month')
          ? `${now.getUTCFullYear()}-${now.getUTCMonth() + 1}`
          : dateStr;

    const inputHash = this.hashInput({
      userId: params.userId || 'public',
      sign,
      period,
      periodKey,
      birthContext,
      interests: params.interests || [],
    });

    if (params.userId) {
      const cached = await this.prisma.featureResult.findFirst({
        where: {
          userId: params.userId,
          featureType: 'horoscope',
          inputHash,
          status: 'completed',
        },
        orderBy: { createdAt: 'desc' },
      });
      if (cached && cached.resultContent) {
        return cached.resultContent as unknown as PersonalizedHoroscopeResult;
      }
    }

    const prompt = `
You are an authentic Vedic astrologer. Generate a personalised ${period} horoscope in clear, warm Hinglish.
SEEKER: ${seekerName}
ZODIAC SIGN: ${sign}
PERIOD: ${period} (${periodKey})
${birthContext}
INTERESTS: ${(params.interests || []).join(', ') || 'Career, Relationships, Wellbeing'}

RULES:
1. Tailor the reading to ${sign}, the ${period} timeframe, and the user's birth context if provided.
2. Do NOT fabricate fake astronomical transits or claim outcomes are guaranteed.
3. Do NOT predict illness, accidents, or death.
4. Return strictly valid JSON:
{
  "sign": "${sign}",
  "period": "${period}",
  "date": "${dateStr}",
  "title": "Short inspiring title",
  "notificationSnippet": "1-2 line summary (max 120 chars)",
  "overview": "General outlook for ${period} (2-3 sentences)",
  "careerFinance": "Career and finance guidance (2-3 sentences)",
  "loveRelationship": "Relationships guidance (2 sentences)",
  "healthWellness": "Health and wellbeing guidance (2 sentences)",
  "personalGrowth": "Personal & spiritual growth guidance (2 sentences)",
  "luckyColor": "Color",
  "luckyNumber": "Number",
  "luckyTime": "Time window",
  "luckyGemstone": "Gemstone",
  "cosmicMantra": "Vedic mantra"
}
`;

    const { json: parsed, model } = await this.callGeminiJson([{ text: prompt }], 0.8);

    const result: PersonalizedHoroscopeResult = {
      sign: parsed.sign || sign,
      period: parsed.period || period,
      date: parsed.date || dateStr,
      title: String(parsed.title || `${sign} ${period} Forecast`),
      notificationSnippet: String(parsed.notificationSnippet || ''),
      overview: String(parsed.overview || ''),
      careerFinance: String(parsed.careerFinance || ''),
      loveRelationship: String(parsed.loveRelationship || ''),
      healthWellness: String(parsed.healthWellness || ''),
      personalGrowth: String(parsed.personalGrowth || ''),
      luckyColor: String(parsed.luckyColor || ''),
      luckyNumber: String(parsed.luckyNumber || ''),
      luckyTime: String(parsed.luckyTime || ''),
      luckyGemstone: String(parsed.luckyGemstone || ''),
      cosmicMantra: String(parsed.cosmicMantra || ''),
      disclaimer:
        'Astrological horoscopes are offered for reflection and guidance; outcomes are not guaranteed.',
      provider: 'gemini',
      modelVersion: model,
    };

    if (params.userId) {
      await this.prisma.featureResult
        .create({
          data: {
            userId: params.userId,
            featureType: 'horoscope',
            inputHash,
            inputSummary: { sign, period, periodKey },
            resultContent: result as any,
            provider: 'gemini',
            modelVersion: model,
            status: 'completed',
          },
        })
        .catch(() => {});
    }

    return result;
  }

  /**
   * Input-dependent Vastu Shastra analysis with optional floor-plan image inspection.
   * Distinguishes traditional Vastu principles from practical/scientific architectural facts.
   */
  public static async analyzeVastu(params: {
    userId: string;
    propertyType: string;
    roomOrArea: string;
    orientation: string;
    entranceDirection: string;
    roomArrangement?: string;
    concern?: string;
    floorPlanBase64?: string;
  }): Promise<VastuAnalysisResult> {
    const cleanPlan = (params.floorPlanBase64 || '').replace(
      /^data:image\/[a-zA-Z0-9+.-]+;base64,/,
      ''
    );

    const inputHash = this.hashInput({
      propertyType: params.propertyType,
      roomOrArea: params.roomOrArea,
      orientation: params.orientation,
      entranceDirection: params.entranceDirection,
      roomArrangement: params.roomArrangement || '',
      concern: params.concern || '',
      hasPlan: cleanPlan.length > 100
        ? crypto.createHash('sha256').update(cleanPlan).digest('hex')
        : 'none',
    });

    const prompt = `
You are a Vastu Shastra & spatial wellness advisor.
Analyze ONLY the actual submitted property details below (and the attached floor plan image if provided).

SUBMITTED DETAILS:
- Property Type: ${params.propertyType}
- Room / Area Analysed: ${params.roomOrArea}
- Overall Orientation: ${params.orientation}
- Main Entrance Direction: ${params.entranceDirection}
- Room Arrangement: ${params.roomArrangement || 'Not specified'}
- Specific Concern: ${params.concern || 'General harmony'}

RULES:
1. Base recommendations strictly on these inputs — do NOT give generic boilerplate.
2. Clearly separate traditional Vastu recommendations from scientifically established architectural/ergonomic facts (such as natural daylight, ventilation, acoustics, clutter reduction).
3. If a floor plan image is attached, inspect ONLY what is actually visible. Never claim to detect dimensions or compass directions that are not clearly marked on the image; list any missing details in "missingInformation".
4. Return strictly valid JSON:
{
  "vastuScore": 78,
  "summary": "Specific 2-3 sentence assessment for this ${params.propertyType} (${params.roomOrArea})",
  "traditionalRecommendations": ["Recommendation 1", "Recommendation 2", "Recommendation 3"],
  "scientificAndPracticalNotes": ["Practical lighting/ventilation/layout fact 1", "Fact 2"],
  "missingInformation": ["Any missing compass/measurement info needed for deeper accuracy"],
  "floorPlanObservation": "What is visible in the floor plan (or empty string if none attached)"
}
`;

    const parts: any[] = [{ text: prompt }];
    if (cleanPlan.length > 100) {
      parts.push({
        inline_data: {
          mime_type: 'image/jpeg',
          data: cleanPlan,
        },
      });
    }

    const { json: parsed, model } = await this.callGeminiJson(parts, 0.5);

    const result: VastuAnalysisResult = {
      vastuScore: Math.max(0, Math.min(100, Number(parsed.vastuScore) || 70)),
      summary: String(parsed.summary || ''),
      traditionalRecommendations: Array.isArray(parsed.traditionalRecommendations)
        ? parsed.traditionalRecommendations.map(String)
        : [],
      scientificAndPracticalNotes: Array.isArray(parsed.scientificAndPracticalNotes)
        ? parsed.scientificAndPracticalNotes.map(String)
        : [],
      missingInformation: Array.isArray(parsed.missingInformation)
        ? parsed.missingInformation.map(String)
        : [],
      floorPlanObservation: parsed.floorPlanObservation
        ? String(parsed.floorPlanObservation)
        : undefined,
      provider: 'gemini',
      modelVersion: model,
    };

    await this.prisma.featureResult
      .create({
        data: {
          userId: params.userId,
          featureType: 'vastu',
          inputHash,
          inputSummary: {
            propertyType: params.propertyType,
            roomOrArea: params.roomOrArea,
            orientation: params.orientation,
            entranceDirection: params.entranceDirection,
          },
          resultContent: result as any,
          provider: 'gemini',
          modelVersion: model,
          status: 'completed',
        },
      })
      .catch(() => {});

    return result;
  }
}
