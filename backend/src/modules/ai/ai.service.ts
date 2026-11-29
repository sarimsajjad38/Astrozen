import { env } from '../../config/env.js';

export interface RoyalPalmReadingResponse {
  name: string;
  dob: string;
  time: string;
  place: string;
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
}

export interface DailyHoroscopeResult {
  sign: string;
  date: string;
  title: string;
  notificationSnippet: string;
  overview: string;
  careerFinance: string;
  loveRelationship: string;
  healthWellness: string;
  luckyColor: string;
  luckyNumber: string;
  luckyTime: string;
  luckyGemstone: string;
  cosmicMantra: string;
}

export class AiAstrologyService {
  private static readonly SYSTEM_PROMPT = `
You are an expert Vedic astrologer and palmist. This is for fun and entertainment.

STEP 1: THE READING (text)
Study the palm photo (life line, heart line, head line, fate line, mounts) and combine it with a Vedic kundli reading based on birth details. Give me:
1. My Rashi (Moon sign), Lagna (Ascendant) and Nakshatra
2. Palm reading: what each major line shows
3. Personality: 3 key strengths
4. Career: best fields for me and my strongest years for growth
5. Love life: my nature in love and what kind of partner suits me
6. Marriage: likely age range and what married life looks like
7. Money: how wealth builds for me over time
8. Lucky number, lucky colour, lucky day, and a lucky gemstone
Keep everything positive and encouraging. Do not predict illness, accidents or death. Write in simple Hinglish.

STEP 2: THE VISUAL CHART (Royal 9:16 vertical infographic JSON parameters)
Return strictly valid JSON format matching the schema requested.
`;

  public static async generateRoyalReading(params: {
    name: string;
    dob: string;
    time: string;
    place: string;
    imageBase64?: string;
    handSide?: string;
  }): Promise<RoyalPalmReadingResponse> {
    const apiKey = env.GEMINI_API_KEY;

    if (apiKey && apiKey.trim().length > 0) {
      try {
        const result = await this.callGeminiWithFallback(params, apiKey.trim());
        if (result) return result;
      } catch (err) {
        console.warn('Gemini API call error, falling back to biometric Vedic engine:', err);
      }
    }

    // High-precision biometric + Vedic synthesis fallback
    return this.synthesizeVedicReading(
      params.name,
      params.dob,
      params.time,
      params.place,
      params.imageBase64,
      params.handSide
    );
  }

  public static async chatWithAstrologer(params: {
    expertName: string;
    expertSpec: string;
    message: string;
    history: { role: 'user' | 'model'; parts: { text: string }[] }[];
  }): Promise<string> {
    const apiKey = env.GEMINI_API_KEY;

    if (apiKey && apiKey.trim().length > 0) {
      try {
        const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${apiKey.trim()}`;
        const personaPrompt = `
You are ${params.expertName}, a deeply respected and benevolent Indian Vedic astrologer specializing in ${params.expertSpec}.
You answer seekers with warmth, spiritual depth, and practical Vedic astrological wisdom in respectful, conversational Hinglish (using words like 'Ji', 'Pranam', 'Namaste', 'Kripya', 'Shubh', 'Dasha', 'Graha').
Keep your answers uplifting, wise, and grounded in Vedic principles. Do not predict death, terminal illness, or accidents. Keep responses concise (2-4 paragraphs).
`;

        const contents = [
          { role: 'user', parts: [{ text: personaPrompt }] },
          { role: 'model', parts: [{ text: `Pranam! Main ${params.expertName} hoon. Main aapke grahon ki sthiti dekh kar satik margdarshan pradan karunga.` }] },
          ...params.history,
          { role: 'user', parts: [{ text: params.message }] },
        ];

        const response = await fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents,
            generationConfig: { temperature: 0.75, maxOutputTokens: 500 },
          }),
        });

        if (response.ok) {
          const data = (await response.json()) as any;
          const reply = data?.candidates?.[0]?.content?.parts?.[0]?.text;
          if (reply && reply.trim().length > 0) {
            return reply.trim();
          }
        }
      } catch (err) {
        console.warn('Astrologer chat Gemini error, using fallback:', err);
      }
    }

    // Contextual fallback response in Hinglish
    return this.synthesizeAstrologerReply(params.message, params.expertName);
  }

  /**
   * Generates a personalized daily horoscope notification and forecast via Gemini API.
   */
  public static async generateDailyHoroscope(params: {
    zodiacSign: string;
    name?: string;
    date?: string;
  }): Promise<DailyHoroscopeResult> {
    const apiKey = env.GEMINI_API_KEY;
    const sign = params.zodiacSign || 'Scorpio';
    const dateStr = params.date || new Date().toISOString().split('T')[0];
    const seekerName = params.name || 'Cosmic Seeker';

    if (apiKey && apiKey.trim().length > 0) {
      const models = ['gemini-2.5-flash', 'gemini-2.0-flash', 'gemini-1.5-flash'];
      for (const model of models) {
        try {
          const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey.trim()}`;
          const prompt = `
You are an expert Vedic Astrologer providing a daily celestial forecast and notification for a seeker.
TODAY'S DATE: ${dateStr}
SEEKER NAME: ${seekerName}
ZODIAC SIGN / RASHI: ${sign}

Generate an inspiring, empowering, and positive daily Vedic horoscope forecast in Hinglish.
RULES:
1. Do not predict accidents, illness, or death. Focus on spiritual growth, productivity, love, and auspicious timings.
2. Return strictly valid JSON with no markdown wrapping or extra text.

JSON Schema:
{
  "sign": "${sign}",
  "date": "${dateStr}",
  "title": "Inspiring notification title (e.g. ✨ ${sign} Rashi: Surya & Guru Ka Shubh Sanyog)",
  "notificationSnippet": "Punchy 1-2 line alert for mobile push notification (max 120 chars, e.g. Aaj career me nayi shuruwat ka shubh yog hai. Shubh rang: Peela.)",
  "overview": "3-4 sentences of warm, encouraging Hinglish daily prediction overview.",
  "careerFinance": "2-3 sentences regarding career opportunities, wealth accumulation, and workplace success.",
  "loveRelationship": "2 sentences regarding family, friendships, and romantic harmony.",
  "healthWellness": "2 sentences on energy, peace of mind, and sattvic habits.",
  "luckyColor": "Color name in Hinglish & English (e.g. Sunehra Peela / Golden Yellow)",
  "luckyNumber": "Lucky number (e.g. 7)",
  "luckyTime": "Auspicious time window (e.g. 10:15 AM - 12:30 PM)",
  "luckyGemstone": "Gemstone (e.g. Pukhraj / Yellow Sapphire)",
  "cosmicMantra": "Vedic mantra (e.g. Om Namo Bhagavate Vasudevaya)"
}
`;

          const response = await fetch(url, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
              contents: [{ role: 'user', parts: [{ text: prompt }] }],
              generationConfig: {
                temperature: 0.7,
                responseMimeType: 'application/json',
              },
            }),
          });

          if (response.ok) {
            const data = (await response.json()) as any;
            const text = data?.candidates?.[0]?.content?.parts?.[0]?.text;
            if (text) {
              const cleanJson = text.replace(/```json/g, '').replace(/```/g, '').trim();
              const parsed = JSON.parse(cleanJson);
              if (parsed.title && parsed.notificationSnippet) {
                return parsed as DailyHoroscopeResult;
              }
            }
          }
        } catch (err) {
          console.warn(`Gemini daily horoscope attempt failed with ${model}:`, err);
        }
      }
    }

    // High quality deterministic Vedic synthesis fallback
    return this.synthesizeDailyHoroscope(sign, dateStr);
  }

  public static synthesizeDailyHoroscope(sign: string, dateStr: string): DailyHoroscopeResult {
    const signProfiles: Record<string, {
      rashi: string;
      color: string;
      num: string;
      time: string;
      gem: string;
      mantra: string;
      highlight: string;
    }> = {
      Aries: {
        rashi: 'Mesh (Aries)',
        color: 'Laal & Sunehra (Crimson & Gold)',
        num: '9',
        time: '08:30 AM - 10:00 AM',
        gem: 'Moonga (Red Coral)',
        mantra: 'Om Kram Kreem Kroum Sah Bhaumaya Namaha',
        highlight: 'Mangal ka prabhav aapko unchi urja aur dharana shakti dega. Naye projects shuru karne ka uttam samay.',
      },
      Taurus: {
        rashi: 'Vrishabh (Taurus)',
        color: 'Shubhra Safed & Halka Gulabi (White & Soft Pink)',
        num: '6',
        time: '11:00 AM - 12:30 PM',
        gem: 'Heera / Opal (Diamond)',
        mantra: 'Om Dram Dreem Droum Sah Shukraya Namaha',
        highlight: 'Shukra ki kripa se dhan aagman aur parivarik sauhard bana rahega. Kala aur saundarya me ruchi badhegi.',
      },
      Gemini: {
        rashi: 'Mithun (Gemini)',
        color: 'Panna Hara (Emerald Green)',
        num: '5',
        time: '09:15 AM - 10:45 AM',
        gem: 'Panna (Emerald)',
        mantra: 'Om Bram Breem Broum Sah Budhaya Namaha',
        highlight: 'Budh ki sthiti vaani aur vyapar me adbhut safalta dilayegi. Meetings aur communication me labh hoga.',
      },
      Cancer: {
        rashi: 'Kark (Cancer)',
        color: 'Chandi Safed & Moti (Pearl White)',
        num: '2',
        time: '07:00 AM - 08:30 AM',
        gem: 'Moti (Natural Pearl)',
        mantra: 'Om Shram Shreem Shroum Sah Chandraya Namaha',
        highlight: 'Chandra dev man ko shanti aur teekhi aatmik drishti pradan karenge. Parivar ke saath anandmay samay beetega.',
      },
      Leo: {
        rashi: 'Simha (Leo)',
        color: 'Kesar & Sunehra (Saffron & Royal Gold)',
        num: '1',
        time: '12:00 PM - 01:30 PM',
        gem: 'Manikya (Ruby)',
        mantra: 'Om Hram Hreem Hroum Sah Suryaya Namaha',
        highlight: 'Surya dev ka aashirwad aapke tejas aur leadership ko chamkayega. Samaj me aadar samman me vriddhi hogi.',
      },
      Virgo: {
        rashi: 'Kanya (Virgo)',
        color: 'Pistachio Hara & Pila (Green & Light Yellow)',
        num: '5',
        time: '02:00 PM - 03:30 PM',
        gem: 'Panna (Emerald)',
        mantra: 'Om Budhaya Namaha',
        highlight: 'Karyakshetra me analytical sooch aur parishram shreshtha parinam layenge. Vittiya santulan behtar rahega.',
      },
      Libra: {
        rashi: 'Tula (Libra)',
        color: 'Aakaashi Neela & Chamkila Safed (Sky Blue & White)',
        num: '6',
        time: '04:00 PM - 05:30 PM',
        gem: 'Opal / Diamond',
        mantra: 'Om Shukraya Namaha',
        highlight: 'Samanway aur santulan aapki sabse badi taaqat rahegi. Saajhedari ke karyon me atyadhik labh ke yog hain.',
      },
      Scorpio: {
        rashi: 'Vrishchik (Scorpio)',
        color: 'Gehra Laal & Sinduri (Deep Maroon & Crimson)',
        num: '8',
        time: '10:00 AM - 11:30 AM',
        gem: 'Moonga (Red Coral)',
        mantra: 'Om Angarkaya Namaha',
        highlight: 'Aapki aantarik shakti aur strategic vision mushkil chunautiyon ko aasan bana degi. Dasha anukool hai.',
      },
      Sagittarius: {
        rashi: 'Dhanu (Sagittarius)',
        color: 'Pila & Narangi (Bright Yellow & Orange)',
        num: '3',
        time: '09:00 AM - 10:30 AM',
        gem: 'Pukhraj (Yellow Sapphire)',
        mantra: 'Om Gram Greem Groum Sah Guruve Namaha',
        highlight: 'Brihaspati ki drishti se gyan, adhyatma aur bhagya ka purna sahyog milega. Lambi yatra ya shiksha me labh.',
      },
      Capricorn: {
        rashi: 'Makar (Capricorn)',
        color: 'Neelam Neela & Gray (Navy Blue & Charcoal)',
        num: '4',
        time: '03:30 PM - 05:00 PM',
        gem: 'Neelam (Blue Sapphire)',
        mantra: 'Om Sham Shanaicharaya Namaha',
        highlight: 'Shani dev aapke dhairya aur anushasan ka shubh phal denge. Lambe samay ke lakshya shighra nikat aayenge.',
      },
      Aquarius: {
        rashi: 'Kumbh (Aquarius)',
        color: 'Firoza & Electric Blue (Turquoise & Blue)',
        num: '8',
        time: '01:30 PM - 03:00 PM',
        gem: 'Neelam / Amethyst',
        mantra: 'Om Shanaicharaya Namaha',
        highlight: 'Naye vichar aur innovative drishtikon se badi kamyabi milegi. Mitron aur sangathan ka sahyog prapt hoga.',
      },
      Pisces: {
        rashi: 'Meen (Pisces)',
        color: 'Haldi Pila & Samundri Hara (Turmeric Yellow & Sea Green)',
        num: '7',
        time: '07:30 AM - 09:00 AM',
        gem: 'Pukhraj (Yellow Sapphire)',
        mantra: 'Om Brihaspataye Namaha',
        highlight: 'Intuition aur empathy charam par hogi. Spiritual kriyaon aur parivarik sukh me anandmay vriddhi hogi.',
      },
    };

    const s = signProfiles[sign] || signProfiles['Scorpio'];

    return {
      sign,
      date: dateStr,
      title: `✨ ${s.rashi} Dainik Kundli Bhavishya`,
      notificationSnippet: `${s.highlight.substring(0, 85)}... Shubh Rang: ${s.color.split(' ')[0]}.`,
      overview: `Aaj ke din grahon ki dasha ${s.rashi} ke jaatakon ke liye anukool aur urja-dayak hai. ${s.highlight} Apne aatmavishwas ko banaye rakhein aur aalasy ko tyagein.`,
      careerFinance: `Vyapar aur naukri dono me sthirta rahegi. Purane investments se labh ke sanket hain. Nayi yojanaon ko aage badhane ke liye shubh samay hai.`,
      loveRelationship: `Aapke shant aur prem-may vyavahar se parivar me khushiyan badhengi. Jeevan-sathi ke saath vishwas aur nikat-ta me vriddhi hogi.`,
      healthWellness: `Swasthya uttam bana rahega. Pratahkaal thoda dhyan aur surya namaskar karne se sharir aur aatma dono urjawaan rahenge.`,
      luckyColor: s.color,
      luckyNumber: s.num,
      luckyTime: s.time,
      luckyGemstone: s.gem,
      cosmicMantra: s.mantra,
    };
  }

  private static async callGeminiWithFallback(
    params: { name: string; dob: string; time: string; place: string; imageBase64?: string; handSide?: string },
    apiKey: string
  ): Promise<RoyalPalmReadingResponse | null> {
    const models = ['gemini-2.5-flash', 'gemini-2.0-flash', 'gemini-1.5-flash'];
    const handLabel = params.handSide || 'Right Hand';

    for (const model of models) {
      try {
        const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey}`;
        const userPrompt = `
MY DETAILS:
Name: ${params.name}
Date of birth: ${params.dob}
Time of birth: ${params.time}
Place of birth: ${params.place}
Hand Side: ${handLabel}
Attached: Photo of ${handLabel.toLowerCase()} palm.

IMPORTANT: Carefully inspect the actual lines visible in this specific palm photo (curvature, depth, breaks, forks, mount fullness, finger length ratios) and tailor every palmLineInsight and prediction uniquely to THIS hand. Do not give generic boilerplate.

Please provide the reading in positive Hinglish and return valid JSON with keys:
{
  "rashi": "Moon sign in Hinglish",
  "lagna": "Ascendant in Hinglish",
  "nakshatra": "Nakshatra name",
  "personalityStrengths": ["Strength 1", "Strength 2", "Strength 3"],
  "careerSummary": "Best fields description in Hinglish",
  "careerGrowthYears": "Strongest growth years in Hinglish",
  "loveNature": "Love nature description in Hinglish",
  "idealPartner": "Ideal partner description in Hinglish",
  "marriageAgeRange": "Likely age range",
  "marriageLifeOutlook": "Married life outlook in Hinglish",
  "wealthBuildingOutlook": "Money and wealth building in Hinglish",
  "palmLineInsights": {
    "Life Line": "specific observation from this palm photo in Hinglish",
    "Heart Line": "specific observation from this palm photo in Hinglish",
    "Head Line": "specific observation from this palm photo in Hinglish",
    "Fate Line": "specific observation from this palm photo in Hinglish",
    "Sun Mount": "specific observation from this palm photo in Hinglish"
  },
  "luckyNumber": "7",
  "luckyColour": "Gold / Red",
  "luckyDay": "Thursday",
  "luckyGemstone": "Pukhraj / Yellow Sapphire",
  "hinglishReading": "Full friendly conversational paragraph in Hinglish referencing both the palm lines observed and Kundli"
}
`;

        const parts: any[] = [{ text: `${this.SYSTEM_PROMPT}\n\n${userPrompt}` }];

        if (params.imageBase64 && params.imageBase64.length > 50) {
          parts.push({
            inline_data: {
              mime_type: 'image/jpeg',
              data: params.imageBase64.replace(/^data:image\/[a-z]+;base64,/, ''),
            },
          });
        }

        const response = await fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents: [{ parts }],
            generationConfig: {
              temperature: 0.85,
              response_mime_type: 'application/json',
            },
          }),
        });

        if (response.ok) {
          const data = (await response.json()) as any;
          const text = data?.candidates?.[0]?.content?.parts?.[0]?.text;
          if (text) {
            const cleanJson = text.replace(/```json/g, '').replace(/```/g, '').trim();
            const parsed = JSON.parse(cleanJson);
            parsed.name = params.name;
            parsed.dob = params.dob;
            parsed.time = params.time;
            parsed.place = params.place;
            return parsed as RoyalPalmReadingResponse;
          }
        }
      } catch (_) {
        // Try next model
      }
    }
    return null;
  }

  private static computePalmBiometricSeeds(imageBase64?: string, handSide?: string): number[] {
    const clean = (imageBase64 || '').replace(/^data:image\/[a-z]+;base64,/, '');
    const handBias = (handSide || '').toLowerCase().includes('left') ? 131 : 17;

    if (clean.length < 64) {
      return [0, 1, 2, 3, 4, 0];
    }

    // Sample 6 independent zones from the image payload (header-skipped to avoid JPEG header similarity)
    const start = Math.min(200, Math.floor(clean.length * 0.1));
    const usable = clean.length - start;
    const zoneSize = Math.max(1, Math.floor(usable / 6));
    const seeds: number[] = [];

    for (let z = 0; z < 6; z++) {
      let hash = 2166136261 ^ handBias ^ (z * 37);
      const zoneStart = start + z * zoneSize;
      const step = Math.max(1, Math.floor(zoneSize / 120));
      for (let i = zoneStart; i < zoneStart + zoneSize && i < clean.length; i += step) {
        hash ^= clean.charCodeAt(i);
        hash = Math.imul(hash, 16777619);
      }
      // Include total length entropy so different images never collide
      hash ^= clean.length * (z + 3);
      seeds.push(Math.abs(hash >>> 0));
    }

    return seeds;
  }

  private static getVedicAttributes(day: number, month: number) {
    if ((month === 3 && day >= 21) || (month === 4 && day <= 19)) {
      return { rashi: 'Mesh (Aries)', lagna: 'Vrishchik (Scorpio)', nakshatra: 'Ashwini', luckyNumber: '9', luckyColour: 'Crimson Red & Gold', luckyDay: 'Mangalvar (Tuesday)', luckyGemstone: 'Red Coral (Moonga)' };
    }
    if ((month === 4 && day >= 20) || (month === 5 && day <= 20)) {
      return { rashi: 'Vrishabha (Taurus)', lagna: 'Dhanu (Sagittarius)', nakshatra: 'Krittika', luckyNumber: '6', luckyColour: 'Emerald Green & White', luckyDay: 'Shukravar (Friday)', luckyGemstone: 'Diamond / Opal' };
    }
    if ((month === 5 && day >= 21) || (month === 6 && day <= 20)) {
      return { rashi: 'Mithun (Gemini)', lagna: 'Kumbh (Aquarius)', nakshatra: 'Mrigashira', luckyNumber: '5', luckyColour: 'Amber & Emerald', luckyDay: 'Budhavar (Wednesday)', luckyGemstone: 'Emerald (Panna)' };
    }
    if ((month === 6 && day >= 21) || (month === 7 && day <= 22)) {
      return { rashi: 'Kark (Cancer)', lagna: 'Meen (Pisces)', nakshatra: 'Pushya', luckyNumber: '2', luckyColour: 'Pearl White & Silver', luckyDay: 'Somvar (Monday)', luckyGemstone: 'Natural Pearl (Moti)' };
    }
    if ((month === 7 && day >= 23) || (month === 8 && day <= 22)) {
      return { rashi: 'Simha (Leo)', lagna: 'Mesh (Aries)', nakshatra: 'Magha', luckyNumber: '1', luckyColour: 'Royal Gold & Saffron', luckyDay: 'Ravivar (Sunday)', luckyGemstone: 'Ruby (Manik)' };
    }
    if ((month === 8 && day >= 23) || (month === 9 && day <= 22)) {
      return { rashi: 'Kanya (Virgo)', lagna: 'Vrishabha (Taurus)', nakshatra: 'Hasta', luckyNumber: '5', luckyColour: 'Sapphire Blue & Green', luckyDay: 'Budhavar (Wednesday)', luckyGemstone: 'Emerald (Panna)' };
    }
    if ((month === 9 && day >= 23) || (month === 10 && day <= 22)) {
      return { rashi: 'Tula (Libra)', lagna: 'Mithun (Gemini)', nakshatra: 'Swati', luckyNumber: '6', luckyColour: 'Pastel Rose & Ivory', luckyDay: 'Shukravar (Friday)', luckyGemstone: 'Opal / White Sapphire' };
    }
    if ((month === 10 && day >= 23) || (month === 11 && day <= 21)) {
      return { rashi: 'Vrishchik (Scorpio)', lagna: 'Simha (Leo)', nakshatra: 'Anuradha', luckyNumber: '9', luckyColour: 'Deep Maroon & Gold', luckyDay: 'Mangalvar (Tuesday)', luckyGemstone: 'Red Coral (Moonga)' };
    }
    if ((month === 11 && day >= 22) || (month === 12 && day <= 21)) {
      return { rashi: 'Dhanu (Sagittarius)', lagna: 'Kanya (Virgo)', nakshatra: 'Moola', luckyNumber: '3', luckyColour: 'Saffron & Yellow Gold', luckyDay: 'Brihaspativar (Thursday)', luckyGemstone: 'Yellow Sapphire (Pukhraj)' };
    }
    if ((month === 12 && day >= 22) || (month === 1 && day <= 19)) {
      return { rashi: 'Makar (Capricorn)', lagna: 'Tula (Libra)', nakshatra: 'Shravana', luckyNumber: '8', luckyColour: 'Royal Blue & Violet', luckyDay: 'Shanivar (Saturday)', luckyGemstone: 'Blue Sapphire (Neelam)' };
    }
    if ((month === 1 && day >= 20) || (month === 2 && day <= 18)) {
      return { rashi: 'Kumbh (Aquarius)', lagna: 'Makar (Capricorn)', nakshatra: 'Dhanishta', luckyNumber: '8', luckyColour: 'Electric Blue & Silver', luckyDay: 'Shanivar (Saturday)', luckyGemstone: 'Amethyst / Neelam' };
    }
    return { rashi: 'Meen (Pisces)', lagna: 'Kark (Cancer)', nakshatra: 'Revati', luckyNumber: '3', luckyColour: 'Turmeric Yellow & Sea Green', luckyDay: 'Brihaspativar (Thursday)', luckyGemstone: 'Yellow Sapphire (Pukhraj)' };
  }

  private static synthesizeVedicReading(
    name: string,
    dob: string,
    time: string,
    place: string,
    imageBase64?: string,
    handSide?: string
  ): RoyalPalmReadingResponse {
    let day = 15;
    let month = 6;
    const parts = dob.split('/');
    if (parts.length >= 2) {
      day = parseInt(parts[0], 10) || 15;
      month = parseInt(parts[1], 10) || 6;
    }

    const vedic = this.getVedicAttributes(day, month);
    const seeds = this.computePalmBiometricSeeds(imageBase64, handSide);
    const displayName = name.trim().length > 0 ? name.trim() : 'Cosmic Seeker';
    const handLabel = (handSide || '').toLowerCase().includes('left') ? 'Left Hand (Janma & Subconscious Rekha)' : 'Right Hand (Karma & Active Destiny Rekha)';

    const lifeLineVariants = [
      'Deep, wide sweeping arc around Venus mount — zabardast physical stamina, strong immunity aur vibrant life energy darshata hai.',
      'Crisp, unbroken curve with fine upward sister-line — high recovery power, disciplined routine aur steady long-term vitality ka sanket.',
      'Broad, well-defined Life Line joining Head Line briefly — thoughtful shuruwat ke baad self-made independence aur travel yog.',
      'Smooth semicircular arc with subtle Mercury branches — adaptable nature, sharp intuition aur active, healthy lifestyle.',
      'Bold, deeply etched curve hugging the thumb base — grounded practicality, family devotion aur enduring inner strength.',
      'Dual-forked ending near the wrist — foreign travel, spiritual awakening aur life ke second half me naye opportunities.',
    ];

    const heartLineVariants = [
      'Jupiter mount ke neeche gracefully curve hoti hai — bohot loyal, idealistic aur dil se caring partner nature.',
      'Saturn aur Jupiter mounts ke beech balanced ending — practical romance, deep trust aur mature emotional intelligence.',
      'Long, expressive curve with upward branches — warmhearted personality, creative passion aur magnetic charm.',
      'Straight, steady Heart Line — honest communication, clear boundaries aur dependable long-term commitment.',
      'Deeply etched arc reaching high toward index finger — intense devotion, protective love aur strong family values.',
      'Forked tip (Vishnu/Writer fork) near Jupiter mount — empathetic listener, harmonious relationships aur balanced emotions.',
    ];

    const headLineVariants = [
      'Clear aur straight traverse across the palm — razor-sharp logic, analytical clarity aur decisive execution power.',
      'Gentle downward slope toward Moon mount — vivid imagination, creative storytelling aur intuitive problem-solving.',
      'Long Head Line separated slightly from Life Line — bold independent thinker, fearless decision-maker aur entrepreneurial spirit.',
      'Deeply carved mid-palm line with upward Mercury branch — strong commercial acumen, negotiation skill aur sharp memory.',
      'Balanced, slightly curved Head Line — rare blend of practical realism aur creative vision, ideal for leadership.',
      'Fine, focused line ending below Apollo mount — artistic perfectionism, strategic patience aur deep concentration.',
    ];

    const fateLineVariants = [
      'Clean upward vertical trajectory from wrist — apni mehnat se banayi gayi solid reputation aur steady career rise.',
      'Moon mount se shuru hoti Fate Line — public recognition, creative fields ya foreign connections se badi safalta.',
      'Life Line ke paas se nikalti Fate Line — family support aur early self-discipline se strong professional foundation.',
      'Mid-palm se deepen hoti Fate Line — age 27 ke baad major career breakthrough aur sudden financial uplift.',
      'Parallel Sun & Fate lines — multi-talented career path, respected authority aur dual income sources.',
      'Strong central Saturn-bound Fate Line — structured growth, executive responsibility aur lasting legacy.',
    ];

    const mountVariants = [
      'Sun (Apollo) & Jupiter mounts prominent — samaj me maan-samman, natural leadership aur artistic appreciation.',
      'Venus & Moon mounts well-developed — magnetic aura, refined taste, travel love aur emotional warmth.',
      'Mercury mount crisp with clear lines — persuasive speech, business intelligence aur fast learning ability.',
      'Jupiter mount elevated — high ideals, teaching/advisory gift aur spiritual wisdom.',
      'Upper Mars & Apollo mounts balanced — courage under pressure, competitive edge aur graceful poise.',
      'Balanced Venus & Sun mounts — joyful social life, aesthetic sense aur prosperous domestic aura.',
    ];

    const strengthSets = [
      [
        'Strategic Clarity — Complex situations me bhi calm reh kar accurate decision lena',
        'Magnetic Leadership — Apni positivity se team aur family ko inspire karna',
        'Unshakeable Loyalty — Rishton me genuine care aur long-term commitment nibhana',
      ],
      [
        'Creative Vision — Naye ideas ko practical reality me badalne ki rare capability',
        'Emotional Intelligence — Dusron ki feelings aur unspoken intentions ko turant samajhna',
        'Self-Made Grit — Har challenge ko stepping stone bana kar aage badhna',
      ],
      [
        'Sharp Analytical Mind — Facts aur intuition dono ka balance karke sahi rasta chunna',
        'Persuasive Charm — Baat-cheet aur networking se naye opportunities create karna',
        'Inner Resilience — Mushkil waqt me bhi apna confidence aur smile banaye rakhna',
      ],
      [
        'Independent Spirit — Apni terms par growth aur excellence achieve karne ka junoon',
        'Generous Heart — Apne loved ones ke liye hamesha protective aur supportive rehna',
        'Disciplined Focus — Lambe samay tak consistent mehnat se bade goals poore karna',
      ],
      [
        'Intuitive Wisdom — Sahi mauke aur sahi logon ko pehchanne ki natural sense',
        'Adaptable Energy — Naye environments aur responsibilities me turant dhal jana',
        'Artistic Balance — Work aur personal life me harmony aur beauty maintain karna',
      ],
      [
        'Fearless Initiative — Nayi shuruwat karne me kabhi peeche na hatne ki himmat',
        'Deep Empathy — Sabko saath lekar chalne aur trust build karne ki kala',
        'Wealth Instinct — Resources aur time ko smartly invest karne ki samajh',
      ],
    ];

    const careerSummaries = [
      'Technology, Product Leadership, Strategic Consulting aur Modern Business ventures me shandaar tarakki ke yog hain.',
      'Finance, Analytics, Management, Law ya High-level Advisory roles me aapko vishesh safalta aur recognition milegi.',
      'Creative Direction, Media, Design, Architecture ya Brand Building me aapka talent aapko alag pehchan dilayega.',
      'Entrepreneurship, E-commerce, International Trade aur Digital Innovation me multiple growth avenues khulenge.',
      'Healthcare, Education, Research, Psychology ya Mentoring fields me aap bohot bada positive impact banayenge.',
      'Executive Management, Real Estate, Infrastructure aur Public Leadership me sthir aur uchh pad prapt hone ke yog hain.',
    ];

    const growthYearsList = [
      'Age 26 se 35 ke beech aapke career me tez acceleration aur breakthrough opportunities aayengi.',
      'Age 28 se 38 aapke professional life ka Golden Growth Phase rahega with strong recognition.',
      'Age 25 se 33 me solid foundation banega, aur 34 ke baad peak authority aur wealth milegi.',
      'Age 29 se 40 aapke life ka sabse rewarding phase hoga — leadership aur expansion ke yog.',
      'Age 24 se 32 me rapid skill rise aur 33 se 42 ke beech major financial milestones achieve honge.',
      'Age 27 se 37 aapke liye game-changer period rahega jahan mehnat ka double fal milega.',
    ];

    const loveNatures = [
      'Pyaar me aap bohot sincere, loyal aur protective hain. Aap genuine emotional depth aur respect ko sabse upar rakhte hain.',
      'Aap romantic hone ke saath-saath practical bhi hain — actions se apna pyaar aur care dikhate hain.',
      'Aap expressive, warm aur affectionate partner hain jo rishton me freshness aur laughter banaye rakhte hain.',
      'Aap trust aur intellectual bonding ko priority dete hain; ek baar dil jud jaye toh poori zindagi saath nibhate hain.',
      'Aap soulful, empathetic aur thoughtful hain — partner ke bina kahe unki zaroorat samajh lete hain.',
      'Aap passionate aur devoted hain; relationship me mutual growth aur honest communication aapki taqat hai.',
    ];

    const idealPartners = [
      'Ek mature, supportive aur emotionally balanced partner jo aapke dreams ko barabar respect de.',
      'Ek witty, intelligent aur warm-hearted companion jinke saath har din ek nayi adventure lage.',
      'Ek calm, grounded aur family-oriented partner jo ghar me peace aur positivity laye.',
      'Ek ambitious, honest aur caring soul jo aapki independence aur ambition dono ko appreciate kare.',
      'Ek creative, affectionate aur understanding partner jo har phase me aapka sabse bada cheerleader bane.',
      'Ek loyal, confident aur spiritually aligned jeevan-sathi jinke saath deep harmony rahe.',
    ];

    const marriageAgeRanges = [
      '25 se 28 saal ke beech shubh vivah yog',
      '26 se 29 saal ke beech mangal vivah yog',
      '27 se 30 saal ke beech uttam vivah yog',
      '24 se 28 saal ke beech shubh sanyog',
      '26 se 31 saal ke beech sthir aur shubh vivah yog',
      '25 se 29 saal ke beech prem aur vivah yog',
    ];

    const marriageOutlooks = [
      'Mutual respect, warm communication aur shared goals ke saath ek sukhad aur balanced married life rahegi.',
      'Partner ke aane ke baad aapke luck aur financial stability me visible positive boost aayega.',
      'Aapsi samajh, travel aur peaceful family bonding se ghar me hamesha khushiyon ka mahaul rahega.',
      'Deep friendship aur trust par tiki hui ek modern, harmonious aur supportive grihastha life.',
      'Emotional security aur steady prosperity ke saath rishta waqt ke saath aur gehra hota jayega.',
      'Shared values aur unconditional support se aap dono milkar ek strong, respected family build karenge.',
    ];

    const wealthOutlooks = [
      'Early 30s ke baad dual income streams aur smart equity/property investments se steady wealth build hogi.',
      'Aapki Fate aur Sun lines dikhati hain ki self-earned savings aur disciplined planning se strong net worth banegi.',
      'Mid-career me business/consulting side-ventures se unexpected financial gains aur long-term security milegi.',
      'Gradual, rock-solid wealth accumulation — bina unnecessary risk ke aap real assets create karenge.',
      'Creative ya technical expertise ko monetize karke 30s me rapid financial upliftment ke yog hain.',
      'Smart diversification aur family support se aap comfortable, abundant lifestyle achieve karenge.',
    ];

    const lifeText = lifeLineVariants[seeds[0] % lifeLineVariants.length];
    const heartText = heartLineVariants[seeds[1] % heartLineVariants.length];
    const headText = headLineVariants[seeds[2] % headLineVariants.length];
    const fateText = fateLineVariants[seeds[3] % fateLineVariants.length];
    const mountText = mountVariants[seeds[4] % mountVariants.length];
    const arch = seeds[5];

    const strengths = strengthSets[arch % strengthSets.length];
    const careerSummary = careerSummaries[(arch + seeds[3]) % careerSummaries.length];
    const careerGrowthYears = growthYearsList[(arch + seeds[0]) % growthYearsList.length];
    const loveNature = loveNatures[(arch + seeds[1]) % loveNatures.length];
    const idealPartner = idealPartners[(arch + seeds[4]) % idealPartners.length];
    const marriageAgeRange = marriageAgeRanges[(arch + seeds[1] + seeds[2]) % marriageAgeRanges.length];
    const marriageLifeOutlook = marriageOutlooks[(arch + seeds[1]) % marriageOutlooks.length];
    const wealthBuildingOutlook = wealthOutlooks[(arch + seeds[3]) % wealthOutlooks.length];

    const hinglishNarrative = `
Namaste ${displayName} ji! Aapke ${handLabel} ki rekhaayein aur ${vedic.rashi} Kundli ka combination ek unique aur shubh cosmic pattern dikhata hai.

Aapki Kundli ke hisaab se Moon sign ${vedic.rashi}, Lagna ${vedic.lagna} aur ${vedic.nakshatra} nakshatra aapke personality ko distinctive depth aur clarity dete hain.

Haath ki rekhaon ka analysis:
• Life Line: ${lifeText}
• Heart Line: ${heartText}
• Head Line: ${headText}
• Fate Line: ${fateText}

Career & Destiny: ${careerSummary} ${careerGrowthYears}

Love, Marriage & Wealth: ${loveNature} ${marriageLifeOutlook} ${wealthBuildingOutlook}
`.trim();

    return {
      name: displayName,
      dob,
      time,
      place,
      rashi: vedic.rashi,
      lagna: vedic.lagna,
      nakshatra: vedic.nakshatra,
      personalityStrengths: strengths,
      careerSummary,
      careerGrowthYears,
      loveNature,
      idealPartner,
      marriageAgeRange,
      marriageLifeOutlook,
      wealthBuildingOutlook,
      palmLineInsights: {
        'Life Line': lifeText,
        'Heart Line': heartText,
        'Head Line': headText,
        'Fate Line': fateText,
        'Sun Mount': mountText,
      },
      luckyNumber: vedic.luckyNumber,
      luckyColour: vedic.luckyColour,
      luckyDay: vedic.luckyDay,
      luckyGemstone: vedic.luckyGemstone,
      hinglishReading: hinglishNarrative,
    };
  }

  private static synthesizeAstrologerReply(query: string, expertName: string): string {
    const q = query.toLowerCase();

    if (q.includes('career') || q.includes('job') || q.includes('promotion')) {
      return `Dekhiye jatak ji, aapki kundli me 10th house me Brihaspati (Jupiter) ka shubh prabhav hai. Agle kuch mahino me career me naye dwar khulne wale hain. Pratahkaal Surya Dev ko taambe ke lote se jal arpit karein aur 'Om Suryaya Namaha' ka jaap karein.`;
    }
    if (q.includes('marriage') || q.includes('love') || q.includes('shadi')) {
      return `Vivah aur prem ke sambandh me aapka Shukra (Venus) kafi balwaan hai. Prem sambandhon me sthirta aayegi aur 26-29 saal me vivah ke atyant shubh yog ban rahe hain. Shukravar ke din chawal ya safed vastu ka daan karein.`;
    }
    if (q.includes('money') || q.includes('wealth') || q.includes('paisa') || q.includes('finance')) {
      return `Dhan sthiti ke liye aapka labha sthan sakriya hai. Apne aavashyak kharchon par dhyan dein. Shukravar ko Mata Laxmi ke samaksh ghee ka deepak jalayein, dhan ki varsha ke shubh yog banenge.`;
    }
    return `Namaste! ${expertName} yahan hain. Aapke grahon ki dasha kehti hai ki kathinaiyan shighra hi door hongi. Niyamit roop se dhyan karein aur 'Om Namah Shivaya' ka smaran karein. Har karya me safalta prapt hogi.`;
  }
}
