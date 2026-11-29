import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") return reply(405, { error: "method_not_allowed" });

  let body: { token_hash?: string; email?: string; token?: string };
  try {
    body = await req.json();
  } catch {
    return reply(400, { error: "bad_request" });
  }

  const url = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  const auth = createClient(url, anonKey, {
    auth: { persistSession: false },
  }).auth;

  let result;
  if (body.token_hash) {
    result = await auth.verifyOtp({ token_hash: body.token_hash, type: "email" });
  } else if (body.email && body.token) {
    result = await auth.verifyOtp({
      email: body.email,
      token: body.token,
      type: "email",
    });
  } else {
    return reply(400, { error: "bad_request" });
  }

  const userId = result.data.user?.id;
  if (result.error || !userId) return reply(400, { error: "invalid_code" });

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false },
  });
  const { error } = await admin
    .from("account_activations")
    .upsert({ user_id: userId }, { onConflict: "user_id", ignoreDuplicates: true });

  if (error) {
    console.error(error);
    return reply(500, { error: "server_error" });
  }
  return reply(200, { activated: true });
});