import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const MAX_NOTE_CHARS = 12_000;
const MIN_CONTENT_CHARS = 20;
// Mỗi lần gọi tối đa 20 giây, để tổng thời gian khi thử lại vẫn hợp lý.
const GEMINI_TIMEOUT_MS = 20_000;
// Gemini quá tải / giới hạn tạm thời: thử lại có thể thành công.
const RETRY_STATUSES = new Set([429, 500, 503]);

function jsonResponse(
  status: number,
  payload: Record<string, unknown>,
): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });
}

// Gọi Gemini một lần. Trả về text nếu thành công, hoặc mã HTTP nếu lỗi.
async function callGemini(
  model: string,
  apiKey: string,
  prompt: string,
): Promise<{ text?: string; status: number }> {
  const controller = new AbortController();
  const timeoutId = setTimeout(() => controller.abort(), GEMINI_TIMEOUT_MS);
  try {
    const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`;
    const res = await fetch(url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": apiKey,
      },
      body: JSON.stringify({
        contents: [{ role: "user", parts: [{ text: prompt }] }],
      }),
      signal: controller.signal,
    });

    if (!res.ok) {
      console.error(
        `Gemini (${model}) returned HTTP ${res.status}:`,
        await res.text(),
      );
      return { status: res.status };
    }

    const data = await res.json();
    const parts = data?.candidates?.[0]?.content?.parts;
    const text = Array.isArray(parts)
      ? parts
          .map((p: { text?: unknown }) =>
            typeof p?.text === "string" ? p.text : "",
          )
          .join("")
          .trim()
      : "";
    if (!text) console.error(`Gemini (${model}) returned an empty summary`);
    return { text, status: 200 };
  } finally {
    clearTimeout(timeoutId);
  }
}

Deno.serve(async (req: Request): Promise<Response> => {
  // 1. Xử lý CORS preflight cho Web
  if (req.method === "OPTIONS") {
    return new Response("ok", { status: 200, headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse(405, { error: "method_not_allowed" });
  }

  // 2. Kiểm tra header Authorization
  const authHeader = req.headers.get("Authorization");
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return jsonResponse(401, { error: "unauthorized" });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const geminiApiKey = Deno.env.get("GEMINI_API_KEY");
  const geminiModel = Deno.env.get("GEMINI_MODEL") ?? "gemini-flash-latest";
  const fallbackModel = Deno.env.get("GEMINI_FALLBACK_MODEL");

  if (!supabaseUrl || !supabaseAnonKey || !geminiApiKey) {
    console.error("Missing required environment variables for ai-summary");
    return jsonResponse(502, { error: "ai_failed" });
  }

  // 3. Đọc và kiểm tra JSON body { note_id }
  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return jsonResponse(400, { error: "bad_request" });
  }

  const noteId = body.note_id;
  if (typeof noteId !== "string" || !noteId.trim()) {
    return jsonResponse(400, { error: "bad_request" });
  }

  // 4. Tạo Supabase client với anon key + JWT của user (không dùng service_role).
  // RLS trên bảng notes tự kiểm tra quyền đọc của chủ sở hữu hoặc người được share.
  const supabase = createClient(supabaseUrl, supabaseAnonKey, {
    global: {
      headers: { Authorization: authHeader },
    },
    auth: {
      persistSession: false,
      autoRefreshToken: false,
    },
  });

  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser();

  if (authError || !user) {
    return jsonResponse(401, { error: "unauthorized" });
  }

  const { data: note, error: noteError } = await supabase
    .from("notes")
    .select("title, content, is_locked")
    .eq("id", noteId.trim())
    .maybeSingle();

  if (noteError) {
    console.error("Error querying note for ai-summary:", noteError.message);
    if (noteError.code === "22P02") {
      return jsonResponse(404, { error: "not_found" });
    }
    return jsonResponse(500, { error: "db_error" });
  }

  if (!note) {
    return jsonResponse(404, { error: "not_found" });
  }

  // 5. Không tóm tắt note đang khóa và kiểm tra độ dài tối thiểu
  if (note.is_locked === true) {
    return jsonResponse(400, { error: "locked" });
  }

  const title = typeof note.title === "string" ? note.title : "";
  const content = typeof note.content === "string" ? note.content : "";

  if (content.trim().length < MIN_CONTENT_CHARS) {
    return jsonResponse(400, { error: "too_short" });
  }

  const combinedText = `${title}\n\n${content}`.slice(0, MAX_NOTE_CHARS);
  const prompt =
    'Summarize the note below in 2-4 short bullet points that start with "- ".\n' +
    "Rules:\n" +
    "- Write in the main language of the note. If the note mixes languages or the language is unclear, write in English.\n" +
    "- Output only the bullet points: no title, no introduction, no closing sentence.\n" +
    "- Only use information from the note. Do not add anything.\n\n" +
    "---\n" +
    combinedText;

  // 6. Gọi Gemini: thử model chính 2 lần, rồi model dự phòng (nếu có).
  // Chỉ thử lại khi Gemini bận hoặc timeout; sai key/model thì dừng luôn.
  const models = fallbackModel
    ? [geminiModel, geminiModel, fallbackModel]
    : [geminiModel, geminiModel, geminiModel];
  let busy = false;

  for (let i = 0; i < models.length; i++) {
    if (i > 0) await new Promise((resolve) => setTimeout(resolve, 1000));
    try {
      const result = await callGemini(models[i], geminiApiKey, prompt);
      if (result.text) {
        return jsonResponse(200, { summary: result.text });
      }
      busy = RETRY_STATUSES.has(result.status);
      if (!busy) break;
    } catch (err) {
      // Timeout hoặc lỗi mạng tạm thời: thử lại.
      console.error(`Gemini (${models[i]}) request failed or timed out:`, err);
      busy = true;
    }
  }

  return busy
    ? jsonResponse(503, { error: "ai_busy" })
    : jsonResponse(502, { error: "ai_failed" });
});
