const { onRequest } = require('firebase-functions/v2/https');
const admin = require('firebase-admin');
const axios = require('axios');
const FormData = require('form-data');
const Busboy = require('busboy');
const { Readable } = require('stream');

admin.initializeApp();

const OPENAI_API_KEY = process.env.OPENAI_API_KEY || 'not-set';
const ANTHROPIC_API_KEY = process.env.ANTHROPIC_API_KEY || 'not-set';

async function transcribeAudioFast(audioBuffer) {
  const formData = new FormData();
  formData.append('file', Readable.from(audioBuffer), { filename: 'audio.m4a' });
  formData.append('model', 'whisper-1');
  formData.append('language', 'en');
  formData.append('response_format', 'json');

  const response = await axios.post(
    'https://api.openai.com/v1/audio/transcriptions',
    formData,
    {
      headers: {
        Authorization: `Bearer ${OPENAI_API_KEY}`,
        ...formData.getHeaders(),
      },
      maxContentLength: Infinity,
      maxBodyLength: Infinity,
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
  const formData = new FormData();
  formData.append('file', Readable.from(audioBuffer), { filename: 'audio.m4a' });
  formData.append('model', 'whisper-1');
  formData.append('language', 'en');
  formData.append('response_format', 'verbose_json');
  formData.append('timestamp_granularity[]', 'word');

  const response = await axios.post(
    'https://api.openai.com/v1/audio/transcriptions',
    formData,
    {
      headers: {
        Authorization: `Bearer ${OPENAI_API_KEY}`,
        ...formData.getHeaders(),
      },
      maxContentLength: Infinity,
      maxBodyLength: Infinity,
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

async function analyzeTranscript(transcript, topic, duration, maxTokens) {
  const prompt = `You are a professional speaking coach analyzing a practice speech. Provide comprehensive, actionable feedback.

Topic: ${topic}
Duration: ${Math.round(duration)} seconds
Transcript: "${transcript}"

Analyze on these dimensions and return JSON:

1. PACE & TIMING (0-10):
   - Calculate WPM (words per minute based on transcript length and duration)
   - Ideal range: 130-170 WPM = 9-10 score
   - Too fast (>180 WPM) or too slow (<110 WPM) = lower score
   - Note rushed or slow sections
   - Suggest where to add strategic pauses

2. FILLER WORDS (0-10):
   - Count ALL filler words: um, uh, like, so, yeah, you know, basically, actually, literally, kind of, sort of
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
}

Be encouraging but honest. Focus on growth. Provide specific examples.`;

  const response = await axios.post(
    'https://api.anthropic.com/v1/messages',
    {
      model: 'claude-sonnet-4-20250514',
      max_tokens: maxTokens,
      temperature: 0.7,
      messages: [{ role: 'user', content: prompt }],
    },
    {
      headers: {
        'x-api-key': ANTHROPIC_API_KEY,
        'anthropic-version': '2023-06-01',
        'content-type': 'application/json',
      },
    }
  );

  return JSON.parse(response.data.content[0].text.replace(/```json|```/g, '').trim());
}

async function analyzeTranscriptDefault(transcript, topic, duration) {
  return analyzeTranscript(transcript, topic, duration, 3500);
}

async function analyzeTranscriptDetailed(transcript, topic, duration) {
  return analyzeTranscript(transcript, topic, duration, 4000);
}

async function parseMultipartRequest(req) {
  const busboy = Busboy({ headers: req.headers });
  let audioBuffer;
  let topic;
  let duration;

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
  };
}

async function handleAnalyzePractice(req, res, { detailed }) {
  if (req.method !== 'POST') {
    return res.status(405).send('Method Not Allowed');
  }

  try {
    const { audioBuffer, topic, durationSec } = await parseMultipartRequest(req);
    const transcriptionResult = detailed
      ? await transcribeAudioDetailed(audioBuffer)
      : await transcribeAudioFast(audioBuffer);
    const analysis = detailed
      ? await analyzeTranscriptDetailed(transcriptionResult.text, topic, durationSec)
      : await analyzeTranscriptDefault(transcriptionResult.text, topic, durationSec);

    return res.json({
      success: true,
      transcript: transcriptionResult.text,
      words: transcriptionResult.words,
      wordTimestamps: transcriptionResult.words,
      language: transcriptionResult.language,
      analysis,
    });
  } catch (error) {
    console.error(error);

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
