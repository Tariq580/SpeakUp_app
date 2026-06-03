import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import express from "express";
import multer from "multer";

loadDotEnvFile();

function loadDotEnvFile() {
  const filename = fileURLToPath(import.meta.url);
  const dirname = path.dirname(filename);
  const envPath = path.resolve(dirname, "../.env");

  if (!fs.existsSync(envPath)) {
    return;
  }

  const contents = fs.readFileSync(envPath, "utf8");
  for (const rawLine of contents.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith("#")) {
      continue;
    }

    const equalIndex = line.indexOf("=");
    if (equalIndex <= 0) {
      continue;
    }

    const key = line.slice(0, equalIndex).trim();
    let value = line.slice(equalIndex + 1).trim();

    if ((value.startsWith('"') && value.endsWith('"')) || (value.startsWith("'") && value.endsWith("'"))) {
      value = value.slice(1, -1);
    }

    if (!(key in process.env)) {
      process.env[key] = value;
    }
  }
}

const PORT = Number(process.env.PORT || 8080);
const OPENAI_API_KEY = process.env.OPENAI_API_KEY || "";
const OPENAI_TRANSCRIPTION_MODEL = process.env.OPENAI_TRANSCRIPTION_MODEL || "gpt-4o-transcribe";
const ANTHROPIC_API_KEY = process.env.ANTHROPIC_API_KEY || "";
const ANTHROPIC_ANALYSIS_MODEL = process.env.ANTHROPIC_ANALYSIS_MODEL || "claude-sonnet-4-20250514";
const UPSTREAM_TIMEOUT_MS = Number(process.env.UPSTREAM_TIMEOUT_MS || 30_000);
const ENABLE_DEV_AUTH = String(process.env.ENABLE_DEV_AUTH || "").toLowerCase() === "true";
const MAX_AUDIO_BYTES = 15 * 1024 * 1024;
const ACCESS_TOKEN_TTL_MS = 60 * 60 * 1000;
const REFRESH_TOKEN_TTL_MS = 30 * 24 * 60 * 60 * 1000;
const RATE_LIMIT_MESSAGE = "SpeakUp is a little busy right now. Please wait a moment and try again.";
const TEMPORARY_UPSTREAM_MESSAGE = "SpeakUp is having trouble reaching the AI service. Please wait a moment and try again.";
const QUOTA_EXCEEDED_MESSAGE = "Speech processing is temporarily unavailable because the transcription provider quota is exhausted.";

const SUBSCRIPTION_PRODUCTS = [
  {
    id: "speakup.monthly",
    title: "SpeakUp Pro Monthly",
    priceDisplay: "$9.99",
    billingPeriod: "per month",
    isTrialEligible: true,
    durationDays: 30
  },
  {
    id: "speakup.yearly",
    title: "SpeakUp Pro Yearly",
    priceDisplay: "$79.99",
    billingPeriod: "per year",
    isTrialEligible: true,
    durationDays: 365
  }
];

const usersByAppleId = new Map();
const usersById = new Map();
const accessTokens = new Map();
const refreshTokens = new Map();
const entitlementsByUser = new Map();
const sessionsByUser = new Map();

class APIError extends Error {
  constructor({ status, code, message, retryable = false }) {
    super(message);
    this.status = status;
    this.code = code;
    this.retryable = retryable;
  }
}

const app = express();
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: MAX_AUDIO_BYTES }
});

app.use(express.json({ limit: "2mb" }));

app.get("/health", (_req, res) => {
  res.json({
    ok: true,
    service: "speakup-proxy-backend",
    configured: Boolean(OPENAI_API_KEY && ANTHROPIC_API_KEY),
    providers: {
      transcription: Boolean(OPENAI_API_KEY),
      analysis: Boolean(ANTHROPIC_API_KEY)
    },
    devAuthEnabled: ENABLE_DEV_AUTH,
    users: usersById.size
  });
});

app.post("/v1/auth/dev", async (req, res, next) => {
  try {
    if (!ENABLE_DEV_AUTH) {
      throw new APIError({
        status: 403,
        code: "DEV_AUTH_DISABLED",
        message: "Dev auth is disabled on backend.",
        retryable: false
      });
    }

    const body = req.body || {};
    const deviceName = String(body.deviceName || "simulator").trim();
    const email = body.email ? String(body.email).trim() : null;

    const appleUserId = "dev_" + hash(deviceName || "simulator").slice(0, 24);
    const user = upsertUser({ appleUserId, email });
    const session = issueAuthSession(user.id);

    res.json(session);
  } catch (error) {
    next(error);
  }
});

app.post("/v1/auth/apple", async (req, res, next) => {
  try {
    const body = req.body || {};
    const identityToken = String(body.identityToken || "").trim();
    const userIdentifier = String(body.userIdentifier || "").trim();
    const authorizationCode = String(body.authorizationCode || "").trim();
    const email = body.email ? String(body.email).trim() : null;

    if (!identityToken || !authorizationCode) {
      throw new APIError({
        status: 400,
        code: "INVALID_REQUEST",
        message: "identityToken and authorizationCode are required.",
        retryable: false
      });
    }

    const appleUserId = userIdentifier || `apple_${hash(identityToken).slice(0, 24)}`;
    const user = upsertUser({ appleUserId, email });
    const session = issueAuthSession(user.id);

    res.json(session);
  } catch (error) {
    next(error);
  }
});

app.post("/v1/auth/refresh", async (req, res, next) => {
  try {
    const refreshToken = String(req.body?.refreshToken || "").trim();
    if (!refreshToken) {
      throw new APIError({
        status: 400,
        code: "INVALID_REQUEST",
        message: "refreshToken is required.",
        retryable: false
      });
    }

    const record = refreshTokens.get(refreshToken);
    if (!record || record.expiresAtMs <= Date.now()) {
      throw new APIError({
        status: 401,
        code: "UNAUTHORIZED",
        message: "Refresh token is invalid or expired.",
        retryable: false
      });
    }

    refreshTokens.delete(refreshToken);
    const session = issueAuthSession(record.userId);
    res.json(session);
  } catch (error) {
    next(error);
  }
});

app.post("/v1/auth/logout", requireAuth, async (req, res, next) => {
  try {
    accessTokens.delete(req.accessToken);
    res.json({ ok: true });
  } catch (error) {
    next(error);
  }
});

app.delete("/v1/account", requireAuth, async (req, res, next) => {
  try {
    const user = req.user;
    user.status = "deleted";

    for (const [token, record] of accessTokens.entries()) {
      if (record.userId === user.id) {
        accessTokens.delete(token);
      }
    }

    for (const [token, record] of refreshTokens.entries()) {
      if (record.userId === user.id) {
        refreshTokens.delete(token);
      }
    }

    entitlementsByUser.delete(user.id);
    sessionsByUser.delete(user.id);

    res.json({ ok: true });
  } catch (error) {
    next(error);
  }
});

app.get("/v1/subscriptions/products", requireAuth, async (_req, res, next) => {
  try {
    const products = SUBSCRIPTION_PRODUCTS.map(({ durationDays, ...rest }) => rest);
    res.json({ products });
  } catch (error) {
    next(error);
  }
});

app.get("/v1/subscriptions/entitlement", requireAuth, async (req, res, next) => {
  try {
    res.json({ entitlement: getEntitlement(req.user.id) });
  } catch (error) {
    next(error);
  }
});

app.post("/v1/subscriptions/purchase", requireAuth, async (req, res, next) => {
  try {
    const productId = String(req.body?.productId || "").trim();
    const product = SUBSCRIPTION_PRODUCTS.find((item) => item.id === productId);

    if (!product) {
      throw new APIError({
        status: 400,
        code: "INVALID_PRODUCT",
        message: "Unknown productId.",
        retryable: false
      });
    }

    const expiresAtMs = Date.now() + product.durationDays * 24 * 60 * 60 * 1000;
    entitlementsByUser.set(req.user.id, {
      isActive: true,
      planId: product.id,
      expiresAt: new Date(expiresAtMs).toISOString(),
      gracePeriod: false,
      source: "backend"
    });

    res.json({ entitlement: getEntitlement(req.user.id) });
  } catch (error) {
    next(error);
  }
});

app.post("/v1/subscriptions/restore", requireAuth, async (req, res, next) => {
  try {
    res.json({ entitlement: getEntitlement(req.user.id) });
  } catch (error) {
    next(error);
  }
});

app.post("/v1/sessions/sync", requireAuth, async (req, res, next) => {
  try {
    const upserts = Array.isArray(req.body?.upserts) ? req.body.upserts : [];
    const deletedSessionIds = Array.isArray(req.body?.deletedSessionIds) ? req.body.deletedSessionIds : [];

    const userSessions = sessionsByUser.get(req.user.id) || new Map();

    for (const candidate of upserts) {
      const normalized = validatePracticeSession(candidate);
      userSessions.set(normalized.id, normalized);
    }

    for (const id of deletedSessionIds) {
      userSessions.delete(String(id));
    }

    sessionsByUser.set(req.user.id, userSessions);
    res.json({ sessions: listSessions(userSessions) });
  } catch (error) {
    next(error);
  }
});

app.get("/v1/sessions", requireAuth, async (req, res, next) => {
  try {
    const userSessions = sessionsByUser.get(req.user.id) || new Map();
    res.json({ sessions: listSessions(userSessions) });
  } catch (error) {
    next(error);
  }
});

app.get("/v1/compliance/export", requireAuth, async (req, res, next) => {
  try {
    const userSessions = sessionsByUser.get(req.user.id) || new Map();
    const payload = {
      generatedAt: new Date().toISOString(),
      user: serializeUser(req.user.id),
      entitlement: getEntitlement(req.user.id),
      sessions: listSessions(userSessions)
    };

    res.json({ exportJSON: JSON.stringify(payload, null, 2) });
  } catch (error) {
    next(error);
  }
});

app.delete("/v1/compliance/data", requireAuth, async (req, res, next) => {
  try {
    sessionsByUser.delete(req.user.id);
    res.json({ ok: true });
  } catch (error) {
    next(error);
  }
});

app.post("/v1/transcriptions", requireAuth, upload.single("file"), async (req, res, next) => {
  try {
    ensureTranscriptionConfigured();
    ensureSubscriptionActive(req.user.id);

    if (!req.file) {
      throw new APIError({
        status: 400,
        code: "INVALID_REQUEST",
        message: "Missing audio file in form-data field `file`.",
        retryable: false
      });
    }

    if (!req.file.buffer || req.file.buffer.length === 0) {
      throw new APIError({
        status: 400,
        code: "INVALID_REQUEST",
        message: "Uploaded audio file is empty.",
        retryable: false
      });
    }

    const upstreamPayload = await transcribeWithOpenAI(req.file);
    const response = mapTranscriptionResponse(upstreamPayload);
    res.json(response);
  } catch (error) {
    next(error);
  }
});

app.post("/v1/analysis", requireAuth, async (req, res, next) => {
  try {
    ensureAnalysisConfigured();
    ensureSubscriptionActive(req.user.id);

    const body = validateAnalysisRequest(req.body);
    const upstreamPayload = await analyzeWithAnthropic(body);
    const response = validateAnalysisResponse(upstreamPayload);
    res.json(response);
  } catch (error) {
    next(error);
  }
});

app.use((error, _req, res, _next) => {
  if (error instanceof multer.MulterError) {
    if (error.code === "LIMIT_FILE_SIZE") {
      return sendError(
        res,
        new APIError({
          status: 413,
          code: "FILE_TOO_LARGE",
          message: `Audio file exceeds ${Math.floor(MAX_AUDIO_BYTES / (1024 * 1024))}MB limit.`,
          retryable: false
        })
      );
    }

    return sendError(
      res,
      new APIError({
        status: 400,
        code: "UPLOAD_ERROR",
        message: error.message,
        retryable: false
      })
    );
  }

  if (error instanceof APIError) {
    return sendError(res, error);
  }

  console.error("Unhandled error:", error);
  return sendError(
    res,
    new APIError({
      status: 500,
      code: "INTERNAL_ERROR",
      message: "Unexpected server error.",
      retryable: false
    })
  );
});

app.listen(PORT, () => {
  console.log(`SpeakUp backend listening on http://localhost:${PORT}`);
});

function sendError(res, error) {
  res.status(error.status).json({
    code: error.code,
    message: error.message,
    retryable: Boolean(error.retryable)
  });
}

function requireAuth(req, _res, next) {
  try {
    const authorization = String(req.headers.authorization || "");
    if (!authorization.startsWith("Bearer ")) {
      throw new APIError({
        status: 401,
        code: "UNAUTHORIZED",
        message: "Missing bearer token.",
        retryable: false
      });
    }

    const accessToken = authorization.slice("Bearer ".length).trim();
    const record = accessTokens.get(accessToken);

    if (!record || record.expiresAtMs <= Date.now()) {
      accessTokens.delete(accessToken);
      throw new APIError({
        status: 401,
        code: "UNAUTHORIZED",
        message: "Access token is invalid or expired.",
        retryable: false
      });
    }

    const user = usersById.get(record.userId);
    if (!user || user.status !== "active") {
      throw new APIError({
        status: 401,
        code: "UNAUTHORIZED",
        message: "User account is unavailable.",
        retryable: false
      });
    }

    req.user = user;
    req.accessToken = accessToken;
    next();
  } catch (error) {
    next(error);
  }
}

function upsertUser({ appleUserId, email }) {
  let user = usersByAppleId.get(appleUserId);

  if (!user) {
    user = {
      id: `usr_${crypto.randomUUID()}`,
      appleUserId,
      email,
      createdAt: new Date().toISOString(),
      status: "active"
    };
    usersByAppleId.set(appleUserId, user);
    usersById.set(user.id, user);
  } else if (email && !user.email) {
    user.email = email;
  }

  return user;
}

function issueAuthSession(userId) {
  const user = usersById.get(userId);
  if (!user) {
    throw new APIError({
      status: 401,
      code: "UNAUTHORIZED",
      message: "Unknown user.",
      retryable: false
    });
  }

  const accessToken = `atk_${crypto.randomUUID()}_${crypto.randomBytes(8).toString("hex")}`;
  const refreshToken = `rtk_${crypto.randomUUID()}_${crypto.randomBytes(8).toString("hex")}`;

  const accessExpiresAtMs = Date.now() + ACCESS_TOKEN_TTL_MS;
  const refreshExpiresAtMs = Date.now() + REFRESH_TOKEN_TTL_MS;

  accessTokens.set(accessToken, { userId, expiresAtMs: accessExpiresAtMs });
  refreshTokens.set(refreshToken, { userId, expiresAtMs: refreshExpiresAtMs });

  return {
    accessToken,
    refreshToken,
    expiresAt: new Date(accessExpiresAtMs).toISOString(),
    user: serializeUser(userId)
  };
}

function serializeUser(userId) {
  const user = usersById.get(userId);
  const entitlement = getEntitlement(userId);

  return {
    id: user.id,
    appleUserId: user.appleUserId,
    email: user.email || null,
    createdAt: user.createdAt,
    subscriptionTier: entitlement.isActive ? "pro" : "free",
    status: user.status
  };
}

function getEntitlement(userId) {
  const current = entitlementsByUser.get(userId);
  if (!current) {
    return {
      isActive: false,
      planId: null,
      expiresAt: null,
      gracePeriod: false,
      source: "backend"
    };
  }

  if (current.expiresAt && new Date(current.expiresAt).getTime() <= Date.now()) {
    entitlementsByUser.set(userId, {
      isActive: false,
      planId: current.planId,
      expiresAt: current.expiresAt,
      gracePeriod: false,
      source: "backend"
    });

    return {
      isActive: false,
      planId: current.planId,
      expiresAt: current.expiresAt,
      gracePeriod: false,
      source: "backend"
    };
  }

  return current;
}

function ensureSubscriptionActive(userId) {
  const entitlement = getEntitlement(userId);
  if (!entitlement.isActive) {
    throw new APIError({
      status: 402,
      code: "SUBSCRIPTION_REQUIRED",
      message: "Active subscription is required for AI analysis features.",
      retryable: false
    });
  }
}

function listSessions(store) {
  return Array.from(store.values()).sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));
}

function validatePracticeSession(candidate) {
  if (!candidate || typeof candidate !== "object") {
    throw new APIError({
      status: 400,
      code: "INVALID_REQUEST",
      message: "Session payload must be objects.",
      retryable: false
    });
  }

  const requiredStringFields = ["id", "topicId", "topicTitle", "createdAt", "audioFileName", "transcript", "status"];
  for (const key of requiredStringFields) {
    const value = String(candidate[key] || "").trim();
    if (!value) {
      throw new APIError({
        status: 400,
        code: "INVALID_REQUEST",
        message: `Session field '${key}' is required.`,
        retryable: false
      });
    }
  }

  const durationSec = Number(candidate.durationSec);
  if (!Number.isFinite(durationSec) || durationSec < 0 || durationSec > 300) {
    throw new APIError({
      status: 400,
      code: "INVALID_REQUEST",
      message: "Session field 'durationSec' must be in 0...300.",
      retryable: false
    });
  }

  if (!Number.isFinite(new Date(candidate.createdAt).getTime())) {
    throw new APIError({
      status: 400,
      code: "INVALID_REQUEST",
      message: "Session field 'createdAt' must be an ISO date.",
      retryable: false
    });
  }

  const status = String(candidate.status);
  if (!["recorded", "transcribed", "analyzed", "failed"].includes(status)) {
    throw new APIError({
      status: 400,
      code: "INVALID_REQUEST",
      message: "Session field 'status' is invalid.",
      retryable: false
    });
  }

  return {
    id: String(candidate.id),
    topicId: String(candidate.topicId),
    topicTitle: String(candidate.topicTitle),
    createdAt: String(candidate.createdAt),
    durationSec,
    audioFileName: String(candidate.audioFileName),
    transcript: String(candidate.transcript || ""),
    analysis: candidate.analysis || null,
    status
  };
}

function hash(value) {
  return crypto.createHash("sha256").update(value).digest("hex");
}

function ensureTranscriptionConfigured() {
  if (!OPENAI_API_KEY) {
    throw new APIError({
      status: 503,
      code: "BACKEND_NOT_CONFIGURED",
      message: "Backend is missing OPENAI_API_KEY for transcription.",
      retryable: false
    });
  }
}

function ensureAnalysisConfigured() {
  if (!ANTHROPIC_API_KEY) {
    throw new APIError({
      status: 503,
      code: "BACKEND_NOT_CONFIGURED",
      message: "Backend is missing ANTHROPIC_API_KEY for analysis.",
      retryable: false
    });
  }
}

function validateAnalysisRequest(body) {
  if (!body || typeof body !== "object") {
    throw new APIError({
      status: 400,
      code: "INVALID_REQUEST",
      message: "Request body must be JSON.",
      retryable: false
    });
  }

  const topicTitle = String(body.topicTitle || "").trim();
  const transcript = String(body.transcript || "").trim();
  const durationSec = Number(body.durationSec);

  if (!topicTitle) {
    throw new APIError({
      status: 400,
      code: "INVALID_REQUEST",
      message: "`topicTitle` is required.",
      retryable: false
    });
  }

  if (!Number.isFinite(durationSec) || durationSec <= 0) {
    throw new APIError({
      status: 400,
      code: "INVALID_REQUEST",
      message: "`durationSec` must be a positive number.",
      retryable: false
    });
  }

  if (!transcript) {
    throw new APIError({
      status: 400,
      code: "INVALID_REQUEST",
      message: "`transcript` is required.",
      retryable: false
    });
  }

  return { topicTitle, durationSec, transcript };
}

async function transcribeWithOpenAI(file) {
  const form = new FormData();
  form.append(
    "file",
    new Blob([file.buffer], { type: file.mimetype || "audio/m4a" }),
    file.originalname || "audio.m4a"
  );
  form.append("model", OPENAI_TRANSCRIPTION_MODEL);

  // Whisper supports word-level timestamps; newer transcribe models may not.
  if (OPENAI_TRANSCRIPTION_MODEL === "whisper-1") {
    form.append("response_format", "verbose_json");
    form.append("timestamp_granularities[]", "word");
  }

  return callOpenAI({
    url: "https://api.openai.com/v1/audio/transcriptions",
    method: "POST",
    body: form
  });
}

function mapTranscriptionResponse(payload) {
  const transcript = String(payload?.text || payload?.transcript || "").trim();
  if (!transcript) {
    throw new APIError({
      status: 502,
      code: "INVALID_PROVIDER_RESPONSE",
      message: "Provider returned empty transcript.",
      retryable: false
    });
  }

  let wordTimestamps;
  if (Array.isArray(payload?.words)) {
    wordTimestamps = payload.words
      .map((word) => {
        const text = String(word?.word || "").trim();
        const startSec = Number(word?.start);
        const endSec = Number(word?.end);

        if (!text || !Number.isFinite(startSec) || !Number.isFinite(endSec)) {
          return null;
        }
        if (startSec < 0 || endSec < startSec) {
          return null;
        }

        return { word: text, startSec, endSec };
      })
      .filter(Boolean);

    if (wordTimestamps.length === 0) {
      wordTimestamps = undefined;
    }
  }

  return { transcript, wordTimestamps };
}

async function analyzeWithAnthropic({ topicTitle, durationSec, transcript }) {
  const prompt = [
    "Topic: " + topicTitle,
    "Duration seconds: " + durationSec,
    "Transcript:",
    transcript,
    "",
    "Return only valid JSON with this exact shape:",
    "{",
    "  \"pace\": { \"score\": number 0-10, \"feedback\": string, \"wpm\": integer >= 0 },",
    "  \"fillerWords\": { \"score\": number 0-10, \"feedback\": string, \"breakdown\": { string: integer >= 0 } },",
    "  \"content\": { \"score\": number 0-10, \"feedback\": string },",
    "  \"confidence\": { \"score\": number 0-10, \"feedback\": string },",
    "  \"grammarSuggestions\": string[],",
    "  \"wordChoiceSuggestions\": string[],",
    "  \"overallScore\": number 0-10,",
    "  \"encouragement\": string",
    "}",
    "Score each category from 0 to 10.",
    "Use supportive, concise feedback.",
    "For fillerWords.breakdown include common fillers with integer counts.",
    "Set overallScore to the average of the 4 category scores, rounded to 1 decimal place.",
    "Return 2-4 grammarSuggestions and 2-4 wordChoiceSuggestions when possible.",
    "Do not include markdown, code fences, or extra text."
  ].join("\n");

  const payload = {
    model: ANTHROPIC_ANALYSIS_MODEL,
    max_tokens: 1400,
    temperature: 0.2,
    system:
      "You are a speaking coach. Be accurate, encouraging, and specific. Respond with JSON only.",
    messages: [
      {
        role: "user",
        content: prompt
      }
    ]
  };

  const response = await callAnthropic({
    url: "https://api.anthropic.com/v1/messages",
    method: "POST",
    body: JSON.stringify(payload),
    contentType: "application/json"
  });

  const text = Array.isArray(response?.content)
    ? response.content
        .filter((block) => block?.type === "text")
        .map((block) => String(block?.text || ""))
        .join("\n")
        .trim()
    : "";

  if (!text) {
    throw new APIError({
      status: 502,
      code: "INVALID_PROVIDER_RESPONSE",
      message: "Provider returned empty analysis content.",
      retryable: false
    });
  }

  const parsed = parseJSONFromModelText(text);
  if (!parsed || typeof parsed !== "object") {
    throw new APIError({
      status: 502,
      code: "INVALID_PROVIDER_RESPONSE",
      message: "Provider analysis content was not valid JSON.",
      retryable: false
    });
  }

  return parsed;
}
function validateAnalysisResponse(value) {
  const requiredObjects = ["pace", "fillerWords", "content", "confidence"];
  for (const key of requiredObjects) {
    if (!value || typeof value[key] !== "object" || value[key] === null) {
      throw new APIError({
        status: 502,
        code: "INVALID_PROVIDER_RESPONSE",
        message: `Missing required object '${key}' in analysis response.`,
        retryable: false
      });
    }
  }

  const scoreFields = [
    ["pace", "score"],
    ["fillerWords", "score"],
    ["content", "score"],
    ["confidence", "score"],
    ["overallScore", null]
  ];

  for (const [parent, child] of scoreFields) {
    const raw = child ? value[parent]?.[child] : value[parent];
    const score = Number(raw);
    if (!Number.isFinite(score) || score < 0 || score > 10) {
      throw new APIError({
        status: 502,
        code: "INVALID_PROVIDER_RESPONSE",
        message: `Invalid score at '${child ? `${parent}.${child}` : parent}'. Expected 0...10.`,
        retryable: false
      });
    }
  }

  const wpm = Number(value?.pace?.wpm);
  if (!Number.isInteger(wpm) || wpm < 0) {
    throw new APIError({
      status: 502,
      code: "INVALID_PROVIDER_RESPONSE",
      message: "Invalid pace.wpm. Expected non-negative integer.",
      retryable: false
    });
  }

  if (typeof value?.fillerWords?.breakdown !== "object" || value.fillerWords.breakdown === null) {
    throw new APIError({
      status: 502,
      code: "INVALID_PROVIDER_RESPONSE",
      message: "Invalid fillerWords.breakdown. Expected object.",
      retryable: false
    });
  }

  for (const [word, count] of Object.entries(value.fillerWords.breakdown)) {
    const c = Number(count);
    if (!word.trim() || !Number.isInteger(c) || c < 0) {
      throw new APIError({
        status: 502,
        code: "INVALID_PROVIDER_RESPONSE",
        message: `Invalid fillerWords.breakdown entry for '${word}'.`,
        retryable: false
      });
    }
  }

  const textFields = [
    ["pace", "feedback"],
    ["fillerWords", "feedback"],
    ["content", "feedback"],
    ["confidence", "feedback"],
    ["encouragement", null]
  ];

  for (const [parent, child] of textFields) {
    const raw = child ? value[parent]?.[child] : value[parent];
    if (typeof raw !== "string" || raw.trim().length === 0) {
      throw new APIError({
        status: 502,
        code: "INVALID_PROVIDER_RESPONSE",
        message: `Invalid text field '${child ? `${parent}.${child}` : parent}'.`,
        retryable: false
      });
    }
  }

  const grammarSuggestions = Array.isArray(value.grammarSuggestions)
    ? value.grammarSuggestions.map((item) => String(item).trim()).filter(Boolean)
    : [];
  const wordChoiceSuggestions = Array.isArray(value.wordChoiceSuggestions)
    ? value.wordChoiceSuggestions.map((item) => String(item).trim()).filter(Boolean)
    : [];

  return {
    pace: {
      score: Number(value.pace.score),
      feedback: value.pace.feedback.trim(),
      wpm: Number(value.pace.wpm)
    },
    fillerWords: {
      score: Number(value.fillerWords.score),
      feedback: value.fillerWords.feedback.trim(),
      breakdown: Object.fromEntries(
        Object.entries(value.fillerWords.breakdown).map(([word, count]) => [word.trim(), Number(count)])
      )
    },
    content: {
      score: Number(value.content.score),
      feedback: value.content.feedback.trim()
    },
    confidence: {
      score: Number(value.confidence.score),
      feedback: value.confidence.feedback.trim()
    },
    grammarSuggestions,
    wordChoiceSuggestions,
    overallScore: Number(value.overallScore),
    encouragement: value.encouragement.trim()
  };
}

async function callAnthropic({ url, method, body, contentType }) {
  const headers = {
    "x-api-key": ANTHROPIC_API_KEY,
    "anthropic-version": "2023-06-01"
  };

  if (contentType) {
    headers["Content-Type"] = contentType;
  }

  return callProviderWithRetry("anthropic", () => fetchProviderJSON({ url, method, headers, body }));
}
async function callOpenAI({ url, method, body, contentType }) {
  const headers = {
    Authorization: `Bearer ${OPENAI_API_KEY}`
  };

  if (contentType) {
    headers["Content-Type"] = contentType;
  }

  return callProviderWithRetry("openai", () => fetchProviderJSON({ url, method, headers, body }));
}

async function callProviderWithRetry(provider, requestFactory) {
  const maxAttempts = 2;
  let lastError;

  for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
    try {
      return await requestFactory();
    } catch (error) {
      lastError = error;
      console.error("Upstream provider request failed:", {
        provider,
        attempt,
        code: error instanceof APIError ? error.code : error?.name,
        status: error instanceof APIError ? error.status : null,
        message: error?.message || "Unknown upstream error"
      });

      if (attempt >= maxAttempts || !isRetryableUpstreamError(error)) {
        throw error;
      }

      await sleep(retryDelayMs(error));
    }
  }

  throw lastError;
}

async function fetchProviderJSON({ url, method, headers, body }) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), UPSTREAM_TIMEOUT_MS);

  try {
    const response = await fetch(url, {
      method,
      headers,
      body,
      signal: controller.signal
    });

    const text = await response.text();
    const parsed = safeJsonParse(text);

    if (!response.ok) {
      const providerMessage =
        parsed?.error?.message ||
        parsed?.message ||
        `Upstream request failed with status ${response.status}.`;

      const retryAfter = Number(response.headers.get("retry-after"));
      const error = classifyUpstreamError(response.status, providerMessage);
      if (Number.isFinite(retryAfter)) {
        error.retryAfterMs = Math.max(0, retryAfter * 1000);
      }
      throw error;
    }

    if (!parsed) {
      throw new APIError({
        status: 502,
        code: "INVALID_PROVIDER_RESPONSE",
        message: "Provider returned non-JSON response.",
        retryable: false
      });
    }

    return parsed;
  } catch (error) {
    if (error instanceof APIError) {
      throw error;
    }

    if (error?.name === "AbortError") {
      throw new APIError({
        status: 504,
        code: "UPSTREAM_TIMEOUT",
        message: TEMPORARY_UPSTREAM_MESSAGE,
        retryable: true
      });
    }

    throw new APIError({
      status: 503,
      code: "UPSTREAM_UNAVAILABLE",
      message: TEMPORARY_UPSTREAM_MESSAGE,
      retryable: true
    });
  } finally {
    clearTimeout(timeout);
  }
}

function classifyUpstreamError(status, providerMessage) {
  if (isQuotaExceededMessage(status, providerMessage)) {
    return new APIError({
      status: 503,
      code: "UPSTREAM_QUOTA_EXCEEDED",
      message: QUOTA_EXCEEDED_MESSAGE,
      retryable: false
    });
  }

  if (status === 429) {
    return new APIError({
      status: 429,
      code: "UPSTREAM_RATE_LIMIT",
      message: RATE_LIMIT_MESSAGE,
      retryable: true
    });
  }

  if (status >= 500) {
    return new APIError({
      status: 503,
      code: "UPSTREAM_ERROR",
      message: TEMPORARY_UPSTREAM_MESSAGE,
      retryable: true
    });
  }

  return new APIError({
    status: 502,
    code: "UPSTREAM_REJECTED",
    message: providerMessage,
    retryable: false
  });
}

function isRetryableUpstreamError(error) {
  return error instanceof APIError && error.retryable;
}

function isQuotaExceededMessage(status, providerMessage) {
  const normalized = String(providerMessage || "").toLowerCase();
  return status === 429 && (
    normalized.includes("exceeded your current quota") ||
    normalized.includes("check your plan and billing") ||
    normalized.includes("insufficient_quota")
  );
}

function retryDelayMs(error) {
  if (Number.isFinite(error?.retryAfterMs)) {
    return Math.min(error.retryAfterMs, 3_000);
  }

  return 700 + Math.floor(Math.random() * 400);
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function parseJSONFromModelText(text) {
  const normalized = String(text || "").trim();
  if (!normalized) {
    return null;
  }

  const withoutFences = normalized
    .replace(/^```(?:json)?\s*/i, "")
    .replace(/\s*```$/, "")
    .trim();

  const direct = safeJsonParse(withoutFences);
  if (direct) {
    return direct;
  }

  const start = withoutFences.indexOf("{");
  const end = withoutFences.lastIndexOf("}");
  if (start === -1 || end === -1 || end <= start) {
    return null;
  }

  return safeJsonParse(withoutFences.slice(start, end + 1));
}
function safeJsonParse(text) {
  try {
    return JSON.parse(text);
  } catch {
    return null;
  }
}
