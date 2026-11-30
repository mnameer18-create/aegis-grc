// Supabase Edge Function: aegis-ai (deployed version 3, verify_jwt = true)
// Captured from the live project aegis-ai-test on 30 Nov 2026 for version control.
//
// STATUS: LEGACY (Phase 2 AI path). Forwards a signed-in user's question to the n8n
// workflow "AEGIS | Compliance AI Assistant v0.1 | Protected Test" (general guidance
// only, no RAG). Superseded by Phase 10 Platform Intelligence, which the canonical
// app (index.html) uses instead. Not called by index.html; no calls in the last 24h.
// Candidate for retirement — see docs/ASSURANCE.md (NOV-016).
//
// Required secrets (set in Supabase, never in this repo): SUPABASE_URL,
// SUPABASE_ANON_KEY, N8N_WEBHOOK_URL, N8N_WEBHOOK_TOKEN.

import { createClient } from "npm:@supabase/supabase-js@2";

const allowedOrigin =
  "https://mnameer18-create.github.io";

const cors = {
  "Access-Control-Allow-Origin": allowedOrigin,
  "Access-Control-Allow-Headers":
    "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
  "Vary": "Origin",
};

function reply(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: cors,
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: cors });
  }

  if (req.method !== "POST") {
    return reply({ error: "Method not allowed" }, 405);
  }

  if (req.headers.get("origin") !== allowedOrigin) {
    return reply({ error: "Origin not allowed" }, 403);
  }

  const authorization =
    req.headers.get("authorization") || "";

  if (!authorization.startsWith("Bearer ")) {
    return reply({ error: "Login required" }, 401);
  }

  const token = authorization.slice(7);

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!
  );

  const { data, error } =
    await supabase.auth.getUser(token);

  if (error || !data.user) {
    return reply({ error: "Invalid session" }, 401);
  }

  let input: unknown;

  try {
    input = await req.json();
  } catch {
    return reply({ error: "Invalid JSON" }, 400);
  }

  const question =
    typeof input === "object" &&
    input !== null &&
    "question" in input
      ? (input as { question?: unknown }).question
      : undefined;

  if (
    typeof question !== "string" ||
    question.trim().length < 5 ||
    question.length > 2000
  ) {
    return reply({ error: "Invalid question" }, 400);
  }

  const url = Deno.env.get("N8N_WEBHOOK_URL");
  const secret = Deno.env.get("N8N_WEBHOOK_TOKEN");

  if (!url || !secret) {
    return reply({ error: "Backend not configured" }, 503);
  }

  try {
    const result = await fetch(url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Aegis-Test-Token": secret,
      },
      body: JSON.stringify({
        question: question.trim(),
      }),
      signal: AbortSignal.timeout(30000),
    });

    if (!result.ok) {
      return reply({
        error: "AI backend request failed",
      }, 502);
    }

    const output = await result.json();

    return reply({
      answer: String(output.answer || ""),
      mode: output.mode || "general_guidance_only",
      sources: Array.isArray(output.sources)
        ? output.sources
        : [],
      regulatory_sources_verified: false,
      human_review_required: true,
    });
  } catch {
    return reply({
      error: "AI service unavailable",
    }, 502);
  }
});
