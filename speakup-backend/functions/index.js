const { onRequest } = require('firebase-functions/v2/https');
const admin = require('firebase-admin');
const axios = require('axios');
const FormData = require('form-data');
const Busboy = require('busboy');
const { Readable } = require('stream');

admin.initializeApp();

const OPENAI_API_KEY = process.env.OPENAI_API_KEY || 'not-set';
const ANTHROPIC_API_KEY = process.env.ANTHROPIC_API_KEY || 'not-set';
const OPENAI_TRANSCRIPTIONS_URL = 'https://api.openai.com/v1/audio/transcriptions';
const ANTHROPIC_MESSAGES_URL = 'https://api.anthropic.com/v1/messages';
const ANTHROPIC_ANALYSIS_MODEL = 'claude-sonnet-4-6';
const RATE_LIMIT_MESSAGE = 'SpeakUp is a little busy right now. Please wait a moment and try again.';
const TEMPORARY_UPSTREAM_MESSAGE = 'SpeakUp is having trouble reaching the AI service. Please wait a moment and try again.';
const QUOTA_EXCEEDED_MESSAGE = 'Speech processing is temporarily unavailable because the transcription provider quota is exhausted.';

function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

function upstreamStatus(error) {
  return error && error.response ? error.response.status : null;
}

function upstreamMessage(error) {
  return error?.response?.data?.error?.message
    || error?.response?.data?.message
    || error?.message
    || 'Unknown upstream error';
}

function isRetryableUpstreamError(error) {
  const status = upstreamStatus(error);
  if (isQuotaExceededError(error)) {
    return false;
  }

  return [408, 425, 429, 500, 502, 503, 504].includes(status)
    || ['ECONNRESET', 'ETIMEDOUT', 'ECONNABORTED', 'EAI_AGAIN'].includes(error?.code);
}

function isQuotaExceededError(error) {
  const status = upstreamStatus(error);
  const message = upstreamMessage(error).toLowerCase();
  const providerCode = String(error?.response?.data?.error?.code || '').toLowerCase();
  const providerType = String(error?.response?.data?.error?.type || '').toLowerCase();

  return status === 429 && (
    providerCode === 'insufficient_quota'
    || providerType === 'insufficient_quota'
    || message.includes('exceeded your current quota')
    || message.includes('check your plan and billing')
  );
}

function logUpstreamError(error, context, attempt) {
  console.error('Upstream request failed', {
    provider: context.provider,
    endpoint: context.endpoint,
    attempt,
    status: upstreamStatus(error),
    code: error?.code || null,
    message: upstreamMessage(error),
  });
}

function logHandledError(error) {
  console.error('Analyze practice failed', {
    provider: error?.upstreamProvider || null,
    endpoint: error?.upstreamEndpoint || null,
    status: upstreamStatus(error),
    code: error?.code || error?.response?.data?.error?.code || null,
    type: error?.response?.data?.error?.type || null,
    message: upstreamMessage(error),
  });
}

async function callUpstreamWithRetry(context, requestFactory) {
  const maxAttempts = 2;
  let lastError;

  for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
    try {
      return await requestFactory();
    } catch (error) {
      error.upstreamProvider = context.provider;
      error.upstreamEndpoint = context.endpoint;
      lastError = error;
      logUpstreamError(error, context, attempt);

      if (attempt >= maxAttempts || !isRetryableUpstreamError(error)) {
        throw error;
      }

      const retryAfterSeconds = Number(error?.response?.headers?.['retry-after']);
      const retryDelayMs = Number.isFinite(retryAfterSeconds)
        ? Math.min(retryAfterSeconds * 1000, 3000)
        : 700 + Math.floor(Math.random() * 400);
      await sleep(retryDelayMs);
    }
  }

  throw lastError;
}

function upstreamErrorEnvelope(error) {
  if (isQuotaExceededError(error)) {
    return {
      statusCode: 503,
      body: {
        code: 'UPSTREAM_QUOTA_EXCEEDED',
        message: QUOTA_EXCEEDED_MESSAGE,
        retryable: false,
      },
    };
  }

  const status = upstreamStatus(error);
  if (status === 429) {
    return {
      statusCode: 429,
      body: {
        code: 'UPSTREAM_RATE_LIMIT',
        message: RATE_LIMIT_MESSAGE,
        retryable: true,
      },
    };
  }

  if (isRetryableUpstreamError(error)) {
    return {
      statusCode: 503,
      body: {
        code: 'UPSTREAM_UNAVAILABLE',
        message: TEMPORARY_UPSTREAM_MESSAGE,
        retryable: true,
      },
    };
  }

  return null;
}

async function transcribeAudioFast(audioBuffer) {
  const response = await callUpstreamWithRetry(
    { provider: 'openai', endpoint: 'audio.transcriptions.fast' },
    async () => {
      const formData = new FormData();
      formData.append('file', Readable.from(audioBuffer), { filename: 'audio.m4a' });
      formData.append('model', 'whisper-1');
      formData.append('language', 'en');
      formData.append('response_format', 'json');

      return axios.post(
        OPENAI_TRANSCRIPTIONS_URL,
        formData,
        {
          headers: {
            Authorization: `Bearer ${OPENAI_API_KEY}`,
            ...formData.getHeaders(),
          },
          maxContentLength: Infinity,
          maxBodyLength: Infinity,
          timeout: 120000,
        }
      );
    }
  );

  if (response.data.language && response.data.language !== 'en' && response.data.language !== 'english') {
    throw new Error(`Language not supported. Detected: ${response.data.language}. Please speak in English.`);
  }

  return {
    text: response.data.text,
    words: [],
    language: response.data.language,
  };
}

async function transcribeAudioDetailed(audioBuffer) {
  const response = await callUpstreamWithRetry(
    { provider: 'openai', endpoint: 'audio.transcriptions.detailed' },
    async () => {
      const formData = new FormData();
      formData.append('file', Readable.from(audioBuffer), { filename: 'audio.m4a' });
      formData.append('model', 'whisper-1');
      formData.append('language', 'en');
      formData.append('response_format', 'verbose_json');
      formData.append('timestamp_granularity[]', 'word');

      return axios.post(
        OPENAI_TRANSCRIPTIONS_URL,
        formData,
        {
          headers: {
            Authorization: `Bearer ${OPENAI_API_KEY}`,
            ...formData.getHeaders(),
          },
          maxContentLength: Infinity,
          maxBodyLength: Infinity,
          timeout: 120000,
        }
      );
    }
  );

  if (response.data.language && response.data.language !== 'en' && response.data.language !== 'english') {
    throw new Error(`Language not supported. Detected: ${response.data.language}. Please speak in English.`);
  }

  return {
    text: response.data.text,
    words: response.data.words || [],
    language: response.data.language,
  };
}

function sanitizeOptionalText(value) {
  return String(value || '').trim().slice(0, 180);
}

function buildSpeakerInstruction({ source, clipLabel }) {
  if (source !== 'uploadedClip') {
    return 'This analysis is for the person practicing. It is appropriate to refer to the speaker as "you" when giving direct coaching.';
  }

  const speakerLabel = sanitizeOptionalText(clipLabel) || 'the speaker';
  return `This analysis is for an uploaded clip. The speaker's name or description is: ${speakerLabel}. Write all feedback referring to this speaker by name or as "the speaker" — never use "you" or "your" when referring to the speaker.`;
}

function buildFillerRules() {
  return `When identifying filler words, you must use strict contextual analysis. A word is only a filler word if it serves NO meaningful grammatical or semantic purpose in the sentence and is used purely as a hesitation device or verbal habit.
Specific rules:
"you know" — only flag as filler if it appears mid-sentence as a hesitation phrase with no clear referent. Do NOT flag if "you know" has a clear object following it (e.g. "you know what to do", "you know the answer").
"so" — only flag as filler if it appears at the very start of a sentence as pure hesitation with no logical connection to what follows. Do NOT flag "so" when it is used as a conjunction, result connector, or transition with clear logical meaning (e.g. "so we decided", "so the result was", "and so").
"like" — only flag as filler if used as hesitation (e.g. "it was like, really good"). Do NOT flag when used for comparison or as a verb (e.g. "it was like a dream", "I like this").
"you" — never flag as a filler word under any circumstances. It is a pronoun.
"basically", "literally", "actually", "honestly" — flag these only when overused (more than once per 100 words) or when they add no meaning to the sentence.
When in doubt about whether a word is a filler, do NOT flag it. Only flag words you are highly confident are being used as hesitation devices with no semantic value.`;
}

function buildAnalysisSystemPrompt(metadata) {
  return [
    'You are a professional speaking coach analyzing a practice speech. Provide comprehensive, actionable feedback.',
    'Be encouraging but honest. Focus on growth. Provide specific examples.',
    buildSpeakerInstruction(metadata),
    buildFillerRules(),
  ].join('\n\n');
}

function buildAnalysisPrompt({ transcript, topic, duration, clipContext }) {
  const context = sanitizeOptionalText(clipContext);
  return `Topic: ${topic}
Duration: ${Math.round(duration)} seconds
${context ? `Additional context: ${context}\n` : ''}Transcript: "${transcript}"

Analyze on these dimensions and return JSON:

1. PACE & TIMING (0-10):
   - Calculate WPM (words per minute based on transcript length and duration)
   - Ideal range: 130-170 WPM = 9-10 score
   - Too fast (>180 WPM) or too slow (<110 WPM) = lower score
   - Note rushed or slow sections
   - Suggest where to add strategic pauses

2. FILLER WORDS (0-10):
   - Count ALL filler words: um, uh, like, so, yeah, you know, basically, actually, literally, honestly, kind of, sort of
   - Scoring:
     * 0-2 fillers = 10 points
     * 3-5 fillers = 8-9 points
     * 6-10 fillers = 6-7 points
     * 11-15 fillers = 4-5 points
     * 16+ fillers = <4 points
   - Provide exact count for each type
   - Note their timestamps/locations

3. CONTENT CLARITY (0-10):
   - Structure and organization
   - Clear main message
   - Use of examples and evidence
   - Opening strength (check for apologetic language: "might sound", "maybe", "I think", "sorry")
   - Closing strength (penalize weak endings: "so yeah", "that's it", trailing off)
   - Logical flow between ideas

4. CONFIDENCE (0-10):
   - Assertiveness of language
   - Absence of hedging ("maybe", "I think", "sort of", "kind of")
   - No apologetic phrases ("it may sound dumb", "sorry", "this might be wrong")
   - Strong declarative statements
   - Conviction in delivery
   - Penalize heavily for apologetic openings or weak closings

5. VOCABULARY ENHANCEMENT:
   Identify 5-8 words/phrases that could be improved:
   - List original word/phrase used
   - Suggest 2-3 better alternatives
   - Explain why the alternative is better
   - Provide context of where it was used
   Format: Array of objects with: original, alternatives[], reason, context

6. SENTENCE STRUCTURE IMPROVEMENTS:
   Identify 3-5 sentences that could be restructured:
   - Provide original sentence
   - Provide improved version
   - Explain what was improved (clarity, impact, flow, etc.)
   Format: Array of objects with: original, improved, explanation

7. IMPROVED SPEECH VERSION:
   Write a 10/10 version of this speech that:
   - Keeps the same core message and topic
   - Uses stronger vocabulary
   - Has better sentence variety
   - Opens powerfully (no apologies)
   - Closes with impact (no trailing off)
   - Removes all filler words
   - Maintains similar length to original
   - Shows what excellence looks like
   Include a brief explanation of what was improved overall

Return ONLY this JSON structure (no markdown, no code blocks):
{
  "pace": {
    "score": <number 0-10>,
    "wpm": <number>,
    "feedback": "<specific feedback>"
  },
  "fillerWords": {
    "score": <number 0-10>,
    "count": {
      "um": <number>,
      "uh": <number>,
      "like": <number>,
      "so": <number>,
      "yeah": <number>,
      "youKnow": <number>,
      "basically": <number>,
      "actually": <number>,
      "literally": <number>,
      "honestly": <number>,
      "kindOf": <number>,
      "sortOf": <number>
    },
    "feedback": "<specific feedback>"
  },
  "content": {
    "score": <number 0-10>,
    "feedback": "<specific feedback>"
  },
  "confidence": {
    "score": <number 0-10>,
    "feedback": "<specific feedback>"
  },
  "vocabularyEnhancements": [
    {
      "original": "<word/phrase used>",
      "alternatives": ["<better option 1>", "<better option 2>"],
      "reason": "<why these are better>",
      "context": "<where it was used in speech>"
    }
  ],
  "sentenceImprovements": [
    {
      "original": "<original sentence>",
      "improved": "<improved version>",
      "explanation": "<what was improved>"
    }
  ],
  "improvedVersion": {
    "text": "<full 10/10 rewritten speech>",
    "improvements": "<summary of what was changed and why>"
  },
  "overallScore": <number 0-10, average of pace, fillerWords, content, confidence>,
  "encouragement": "<positive, specific, motivating message>"
}`;
}

async function analyzeTranscript(transcript, topic, duration, maxTokens, metadata = {}) {
  const prompt = buildAnalysisPrompt({
    transcript,
    topic,
    duration,
    clipContext: metadata.clipContext,
  });

  const response = await callUpstreamWithRetry(
    { provider: 'anthropic', endpoint: 'messages.analyzeTranscript' },
    async () => axios.post(
      ANTHROPIC_MESSAGES_URL,
      {
        model: ANTHROPIC_ANALYSIS_MODEL,
        max_tokens: maxTokens,
        temperature: 0.7,
        system: buildAnalysisSystemPrompt(metadata),
        messages: [{ role: 'user', content: prompt }],
      },
      {
        headers: {
          'x-api-key': ANTHROPIC_API_KEY,
          'anthropic-version': '2023-06-01',
          'content-type': 'application/json',
        },
        timeout: 120000,
      }
    )
  );

  return JSON.parse(response.data.content[0].text.replace(/```json|```/g, '').trim());
}

async function analyzeTranscriptDefault(transcript, topic, duration) {
  return analyzeTranscript(transcript, topic, duration, 3500);
}

async function analyzeTranscriptDetailed(transcript, topic, duration, metadata = {}) {
  return analyzeTranscript(transcript, topic, duration, 4000, metadata);
}

async function parseMultipartRequest(req) {
  const busboy = Busboy({ headers: req.headers });
  let audioBuffer;
  let topic;
  let duration;
  let source;
  let clipLabel;
  let clipContext;

  await new Promise((resolve, reject) => {
    busboy.on('file', (fieldname, file) => {
      const chunks = [];
      file.on('data', chunk => chunks.push(chunk));
      file.on('end', () => {
        const candidate = Buffer.concat(chunks);
        if (!audioBuffer || candidate.length > audioBuffer.length) {
          audioBuffer = candidate;
        }
      });
    });
    busboy.on('field', (fieldname, value) => {
      if (fieldname === 'topic') topic = value;
      if (fieldname === 'duration') duration = value;
      if (fieldname === 'source') source = value;
      if (fieldname === 'clipLabel') clipLabel = value;
      if (fieldname === 'clipContext') clipContext = value;
    });
    busboy.on('finish', resolve);
    busboy.on('error', reject);

    if (req.rawBody && req.rawBody.length > 0) {
      busboy.end(req.rawBody);
    } else if (req.readable) {
      req.pipe(busboy);
    } else {
      reject(new Error('Empty multipart request body.'));
    }
  });

  if (!audioBuffer) {
    const multipartError = new Error('Audio file is missing from multipart payload.');
    multipartError.code = 'INVALID_MULTIPART';
    throw multipartError;
  }

  return {
    audioBuffer,
    topic: topic && topic.trim() ? topic : 'General Practice',
    durationSec: Number.isFinite(Number(duration)) && Number(duration) > 0 ? Number(duration) : 60,
    source: source === 'uploadedClip' ? 'uploadedClip' : 'liveRecording',
    clipLabel: sanitizeOptionalText(clipLabel),
    clipContext: sanitizeOptionalText(clipContext),
  };
}

async function handleAnalyzePractice(req, res, { detailed }) {
  if (req.method !== 'POST') {
    return res.status(405).send('Method Not Allowed');
  }

  try {
    const { audioBuffer, topic, durationSec, source, clipLabel, clipContext } = await parseMultipartRequest(req);
    const transcriptionResult = detailed
      ? await transcribeAudioDetailed(audioBuffer)
      : await transcribeAudioFast(audioBuffer);
    const metadata = { source, clipLabel, clipContext };
    const analysis = detailed
      ? await analyzeTranscriptDetailed(transcriptionResult.text, topic, durationSec, metadata)
      : await analyzeTranscript(transcriptionResult.text, topic, durationSec, 3500, metadata);

    return res.json({
      success: true,
      transcript: transcriptionResult.text,
      words: transcriptionResult.words,
      wordTimestamps: transcriptionResult.words,
      language: transcriptionResult.language,
      analysis,
    });
  } catch (error) {
    logHandledError(error);

    const upstreamEnvelope = upstreamErrorEnvelope(error);
    if (upstreamEnvelope) {
      return res.status(upstreamEnvelope.statusCode).json(upstreamEnvelope.body);
    }

    if (error.message && error.message.includes('Language not supported')) {
      return res.status(400).json({
        error: 'LANGUAGE_NOT_SUPPORTED',
        code: 'LANGUAGE_NOT_SUPPORTED',
        message: error.message,
        retryable: false,
      });
    }

    if (error.message && error.message.includes('Unexpected end of form')) {
      return res.status(400).json({
        code: 'INVALID_MULTIPART',
        message: 'Malformed multipart upload. Retry recording and try again.',
        retryable: true,
      });
    }

    if (error.code === 'INVALID_MULTIPART') {
      return res.status(400).json({
        code: 'INVALID_MULTIPART',
        message: error.message,
        retryable: true,
      });
    }

    return res.status(500).json({
      code: 'INTERNAL_ERROR',
      message: error.message || 'Unexpected backend error.',
      retryable: false,
    });
  }
}

exports.analyzePractice = onRequest(
  {
    cors: true,
    timeoutSeconds: 540,
    memory: '1GiB',
  },
  async (req, res) => handleAnalyzePractice(req, res, { detailed: false })
);

exports.analyzePracticeDetailed = onRequest(
  {
    cors: true,
    timeoutSeconds: 540,
    memory: '1GiB',
  },
  async (req, res) => handleAnalyzePractice(req, res, { detailed: true })
);

exports.health = onRequest({ cors: true }, (req, res) => {
  res.json({ status: 'ok' });
});
