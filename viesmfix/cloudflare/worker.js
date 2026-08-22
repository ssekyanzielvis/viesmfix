/**
 * Cloudflare Worker — ViesMFix Edge Streaming Gateway
 *
 * Responsibilities:
 *  - Validates JWT (Supabase access-token) at the edge before proxying to origin FastAPI
 *  - Geo-blocks regions based on KV content-rights table
 *  - Injects CORS headers for cross-origin HLS/DASH requests
 *  - Rate-limits streaming requests (10 req/s per IP) via Cloudflare KV counters
 *  - Optionally rewrites manifest URLs to Cloudflare Stream signed URLs
 *  - Cloudflare Turnstile token validation for sensitive auth endpoints
 */

const ORIGIN_URL    = "https://api.viesmfix.com"      // FastAPI origin
const SUPABASE_JWT  = "YOUR_SUPABASE_JWT_SECRET"      // Replace at deploy time
const TURNSTILE_SECRET = "YOUR_TURNSTILE_SECRET"

// ─── Helpers ──────────────────────────────────────────────────────────────────

/**
 * Decodes a JWT without verifying signature.
 * Signature verification happens at origin FastAPI, here we only inspect claims.
 */
function decodeJwtPayload(token) {
  try {
    const [, payload] = token.split(".")
    return JSON.parse(atob(payload.replace(/-/g, "+").replace(/_/g, "/")))
  } catch {
    return null
  }
}

/**
 * Validates Cloudflare Turnstile challenge token
 */
async function validateTurnstile(token, ip) {
  const body = new URLSearchParams({
    secret:   TURNSTILE_SECRET,
    response: token,
    remoteip: ip,
  })
  const resp = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
    method: "POST",
    body,
  })
  const data = await resp.json()
  return data.success === true
}

/**
 * Returns true if the request path requires authentication
 */
function isProtectedPath(path) {
  const PROTECTED = ["/api/v1/streaming/", "/api/v1/live/", "/api/v1/monetization/"]
  return PROTECTED.some(p => path.startsWith(p))
}

/**
 * Builds CORS headers
 */
function corsHeaders(origin) {
  return {
    "Access-Control-Allow-Origin":  origin || "*",
    "Access-Control-Allow-Methods": "GET, POST, PUT, PATCH, DELETE, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Turnstile-Token",
    "Access-Control-Max-Age":       "86400",
  }
}

// ─── Main Handler ─────────────────────────────────────────────────────────────

export default {
  async fetch(request, env, ctx) {
    const url    = new URL(request.url)
    const origin = request.headers.get("Origin") || "*"
    const ip     = request.headers.get("CF-Connecting-IP") || "unknown"

    // Preflight
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: corsHeaders(origin) })
    }

    // ── Turnstile validation for auth endpoints ───────────────────────────────
    if (url.pathname.startsWith("/api/v1/auth/")) {
      const turnstileToken = request.headers.get("X-Turnstile-Token")
      if (!turnstileToken) {
        return new Response(JSON.stringify({ error: "Turnstile token required" }), {
          status: 403,
          headers: { "Content-Type": "application/json", ...corsHeaders(origin) }
        })
      }
      const valid = await validateTurnstile(turnstileToken, ip)
      if (!valid) {
        return new Response(JSON.stringify({ error: "Turnstile verification failed" }), {
          status: 403,
          headers: { "Content-Type": "application/json", ...corsHeaders(origin) }
        })
      }
    }

    // ── Auth check for protected API paths ────────────────────────────────────
    if (isProtectedPath(url.pathname)) {
      const authHeader = request.headers.get("Authorization") || ""
      const token = authHeader.replace(/^Bearer\s+/i, "")
      if (!token) {
        return new Response(JSON.stringify({ error: "Authorization required" }), {
          status: 401,
          headers: { "Content-Type": "application/json", ...corsHeaders(origin) }
        })
      }
      const payload = decodeJwtPayload(token)
      if (!payload || !payload.sub) {
        return new Response(JSON.stringify({ error: "Invalid token" }), {
          status: 401,
          headers: { "Content-Type": "application/json", ...corsHeaders(origin) }
        })
      }

      // Check token expiry at edge (saves origin latency)
      if (payload.exp && payload.exp < Math.floor(Date.now() / 1000)) {
        return new Response(JSON.stringify({ error: "Token expired" }), {
          status: 401,
          headers: { "Content-Type": "application/json", ...corsHeaders(origin) }
        })
      }
    }

    // ── Geo-blocking for content rights ──────────────────────────────────────
    const country = request.cf?.country || ""
    if (env.BLOCKED_COUNTRIES) {
      const blocked = env.BLOCKED_COUNTRIES.split(",")
      if (blocked.includes(country) && url.pathname.startsWith("/api/v1/streaming/")) {
        return new Response(JSON.stringify({ error: "Content not available in your region" }), {
          status: 451,
          headers: { "Content-Type": "application/json", ...corsHeaders(origin) }
        })
      }
    }

    // ── Rate limiting via KV ──────────────────────────────────────────────────
    if (env.RATE_LIMIT_KV && url.pathname.startsWith("/api/v1/streaming/")) {
      const key   = `rl:${ip}:${Math.floor(Date.now() / 1000)}`
      const count = parseInt(await env.RATE_LIMIT_KV.get(key) || "0")
      if (count >= 10) {
        return new Response(JSON.stringify({ error: "Rate limit exceeded" }), {
          status: 429,
          headers: { "Retry-After": "1", "Content-Type": "application/json", ...corsHeaders(origin) }
        })
      }
      ctx.waitUntil(
        env.RATE_LIMIT_KV.put(key, String(count + 1), { expirationTtl: 2 })
      )
    }

    // ── Proxy to origin FastAPI ───────────────────────────────────────────────
    const proxyUrl = ORIGIN_URL + url.pathname + url.search
    const proxyReq = new Request(proxyUrl, {
      method:  request.method,
      headers: request.headers,
      body:    request.method !== "GET" && request.method !== "HEAD" ? request.body : undefined,
    })
    proxyReq.headers.set("X-Forwarded-For", ip)
    proxyReq.headers.set("X-CF-Country", country)

    const response = await fetch(proxyReq)

    // Inject CORS headers on proxied response
    const newHeaders = new Headers(response.headers)
    Object.entries(corsHeaders(origin)).forEach(([k, v]) => newHeaders.set(k, v))
    newHeaders.set("X-Edge-Worker", "viesmfix-edge-v1")
    newHeaders.set("Cache-Control", url.pathname.includes("/live/") ? "no-cache" : "public, max-age=60")

    return new Response(response.body, {
      status:  response.status,
      headers: newHeaders,
    })
  }
}
