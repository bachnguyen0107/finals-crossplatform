import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

interface NoteRow {
  id: string;
  title: string | null;
  content: string | null;
  updated_at: string;
}

interface GeminiCandidatePart {
  text?: string;
}

interface GeminiResponseBody {
  candidates?: Array<{
    content?: {
      parts?: GeminiCandidatePart[];
    };
  }>;
}

interface AiAskModelPayload {
  answer?: unknown;
  source_ids?: unknown;
  enough_information?: unknown;
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function callGemini(params: {
  apiKey: string;
  model: string;
  prompt: string;
}): Promise<
  { ok: true; text: string } | { ok: false; status: number; detail: string }
> {
  const endpoint = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(params.model)}:generateContent`;

  const controller = new AbortController();
  const timeoutId = setTimeout(() => controller.abort(), 20_000);

  try {
    const response = await fetch(endpoint, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": params.apiKey,
      },
      body: JSON.stringify({
        contents: [
          {
            role: "user",
            parts: [{ text: params.prompt }],
          },
        ],
        generationConfig: {
          responseMimeType: "application/json",
        },
      }),
      signal: controller.signal,
    });

    if (!response.ok) {
      const errText = await response.text().catch(() => "");
      console.error(
        `Gemini (${params.model}) returned HTTP ${response.status}: ${errText}`,
      );
      return { ok: false, status: response.status, detail: errText };
    }

    const data = (await response.json()) as GeminiResponseBody;
    const text = (data.candidates?.[0]?.content?.parts ?? [])
      .map((part) => (typeof part.text === "string" ? part.text : ""))
      .join("");
    return { ok: true, text };
  } catch (err) {
    console.error(`Gemini (${params.model}) request failed or timed out:`, err);
    return { ok: false, status: 503, detail: String(err) };
  } finally {
    clearTimeout(timeoutId);
  }
}

async function callGeminiWithRetry(params: {
  apiKey: string;
  primaryModel: string;
  fallbackModel?: string;
  prompt: string;
}): Promise<
  { ok: true; text: string } | { ok: false; kind: "busy" | "failed" }
> {
  const models = [
    params.primaryModel,
    ...(params.fallbackModel && params.fallbackModel !== params.primaryModel
      ? [params.fallbackModel]
      : []),
  ];

  const retryableStatuses = new Set([429, 500, 503]);
  const backoffMs = [400, 900];
  let sawBusy = false;

  for (let mIdx = 0; mIdx < models.length; mIdx++) {
    const model = models[mIdx];
    const maxAttemptsForModel = mIdx === 0 ? 3 : 2;

    for (let attempt = 0; attempt < maxAttemptsForModel; attempt++) {
      const result = await callGemini({
        apiKey: params.apiKey,
        model,
        prompt: params.prompt,
      });

      if (result.ok) {
        return { ok: true, text: result.text };
      }

      if (retryableStatuses.has(result.status)) {
        sawBusy = true;
        if (attempt < maxAttemptsForModel - 1) {
          await sleep(backoffMs[attempt] ?? 1000);
          continue;
        }
        break;
      }

      return { ok: false, kind: "failed" };
    }
  }

  return { ok: false, kind: sawBusy ? "busy" : "failed" };
}

function buildPrompt(question: string, notes: NoteRow[]): string {
  const contextBlocks = notes.map((note) => {
    const title =
      note.title && note.title.trim().length > 0
        ? note.title.trim()
        : "Untitled";
    const rawContent = note.content ?? "";
    const trimmedContent =
      rawContent.length > 1500 ? rawContent.slice(0, 1500) : rawContent;

    return [
      `[NOTE id=${note.id}]`,
      `Title: ${title}`,
      `Content: ${trimmedContent}`,
    ].join("\n");
  });

  return [
    "You are a helpful question-answering assistant over a user's personal notes.",
    "Follow these rules strictly:",
    "1. Answer ONLY using facts explicitly present in the notes provided below. Never use outside knowledge, assumptions, or fabrications.",
    "2. Write the answer in the SAME language as the user's question.",
    "3. Return ONLY valid JSON matching this exact schema:",
    '   {"answer": string, "source_ids": string[], "enough_information": boolean}',
    '4. If the provided notes do not contain enough information to answer the question, set "enough_information": false, "answer": "", and "source_ids": [].',
    '5. When "enough_information" is true, include only the exact note id strings from [NOTE id=...] that actually support your answer in "source_ids".',
    "",
    "NOTES:",
    contextBlocks.join("\n\n"),
    "",
    "QUESTION:",
    question,
  ].join("\n");
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }

  let parsedBody: unknown;
  try {
    parsedBody = await req.json();
  } catch {
    return jsonResponse({ error: "bad_question" }, 400);
  }

  const rawQuestion =
    typeof parsedBody === "object" &&
    parsedBody !== null &&
    "question" in parsedBody &&
    typeof (parsedBody as { question?: unknown }).question === "string"
      ? (parsedBody as { question: string }).question.trim()
      : "";

  if (rawQuestion.length < 3 || rawQuestion.length > 500) {
    return jsonResponse({ error: "bad_question" }, 400);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.toLowerCase().startsWith("bearer ")) {
    return jsonResponse({ error: "unauthorized" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  if (!supabaseUrl || !supabaseAnonKey) {
    console.error("Missing SUPABASE_URL or SUPABASE_ANON_KEY");
    return jsonResponse({ error: "db_error" }, 500);
  }

  const userClient = createClient(supabaseUrl, supabaseAnonKey, {
    global: {
      headers: {
        Authorization: authHeader,
      },
    },
    auth: {
      persistSession: false,
      autoRefreshToken: false,
    },
  });

  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError || !userData?.user) {
    return jsonResponse({ error: "unauthorized" }, 401);
  }

  const { data: notesData, error: notesError } = await userClient
    .from("notes")
    .select("id, title, content, updated_at")
    .eq("is_locked", false)
    .order("updated_at", { ascending: false })
    .limit(60);

  if (notesError) {
    console.error("Failed to query notes:", notesError.message);
    return jsonResponse({ error: "db_error" }, 500);
  }

  const notes = (notesData ?? []) as NoteRow[];
  if (notes.length === 0) {
    return jsonResponse({
      answer: null,
      insufficient: true,
      sources: [],
    });
  }

  const geminiApiKey = Deno.env.get("GEMINI_API_KEY") ?? "";
  const geminiModel = Deno.env.get("GEMINI_MODEL") ?? "gemini-2.5-flash";
  const geminiFallbackModel = Deno.env.get("GEMINI_FALLBACK_MODEL") ?? "";

  if (!geminiApiKey) {
    console.error("Missing GEMINI_API_KEY");
    return jsonResponse({ error: "ai_failed" }, 502);
  }

  const prompt = buildPrompt(rawQuestion, notes);
  const geminiResult = await callGeminiWithRetry({
    apiKey: geminiApiKey,
    primaryModel: geminiModel,
    fallbackModel: geminiFallbackModel || undefined,
    prompt,
  });

  if (!geminiResult.ok) {
    if (geminiResult.kind === "busy") {
      return jsonResponse({ error: "ai_busy" }, 503);
    }
    return jsonResponse({ error: "ai_failed" }, 502);
  }

  let parsedModel: AiAskModelPayload;
  try {
    const cleaned = geminiResult.text
      .replace(/^```json\s*/i, "")
      .replace(/^```\s*/i, "")
      .replace(/\s*```$/i, "")
      .trim();
    parsedModel = JSON.parse(cleaned) as AiAskModelPayload;
  } catch (err) {
    console.error("Failed to parse Gemini JSON:", err, geminiResult.text);
    return jsonResponse({ error: "ai_failed" }, 502);
  }

  const enoughInformation = parsedModel.enough_information === true;
  const answerText =
    typeof parsedModel.answer === "string" ? parsedModel.answer.trim() : "";

  const allowedNotesById = new Map<string, { id: string; title: string }>();
  for (const n of notes) {
    const cleanTitle =
      n.title && n.title.trim().length > 0 ? n.title.trim() : "Untitled";
    allowedNotesById.set(n.id, { id: n.id, title: cleanTitle });
  }

  const rawSourceIds = Array.isArray(parsedModel.source_ids)
    ? parsedModel.source_ids
    : [];

  const seenIds = new Set<string>();
  const validSources: Array<{ id: string; title: string }> = [];

  for (const candidateId of rawSourceIds) {
    if (typeof candidateId !== "string") continue;
    if (seenIds.has(candidateId)) continue;
    const matched = allowedNotesById.get(candidateId);
    if (matched) {
      seenIds.add(candidateId);
      validSources.push(matched);
    }
  }

  if (
    !enoughInformation ||
    validSources.length === 0 ||
    answerText.length === 0
  ) {
    return jsonResponse({
      answer: null,
      insufficient: true,
      sources: [],
    });
  }

  return jsonResponse({
    answer: answerText,
    insufficient: false,
    sources: validSources,
  });
});
