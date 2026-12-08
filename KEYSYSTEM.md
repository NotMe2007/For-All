# Key systems: what they can and can't do

Written for anyone who wants to put a key system on a Roblox script, with or without a backend.
Checked 8 Dec 2026. Free tiers and prices change, so check the links before you pick one.

## Short version

- Anything inside the script runs on the user's PC, so it can be read and patched. Obfuscation (Prometheus, Luraph and the rest) slows people down. It doesn't stop them.
- A key check only holds up when **the server keeps the real script** and hands it out only for a valid key.
- Give every user their **own** key, locked to their device, that you can reset or ban. Never ship one shared or "master" key inside a client file.
- No backend? Use a hosted key system, or put a tiny backend on a free host. Both are below.

## Why checks inside the script get bypassed

| What people do | Why it works |
|---|---|
| Patch out the `if not valid then return end` | The check is code on their PC. They can edit it or skip it. |
| Read a shared key | If everyone gets the same key, it isn't a secret. Anything in `getgenv()` or `_G` can be read by every script in the executor. |
| Decrypt the strings | String encryption ships its own decrypt function in the same file. |
| Load the raw URL directly | A public GitHub raw or CDN link serves the file to anyone, with or without your loader. |
| Spoof the HWID | The HWID is whatever the executor reports. It stops casual key sharing, not a cracker. |
| Fake the server's answer | If the script only asks "is this key valid?" and then runs code it already has, they hook the request and answer "yes". |
| Run an old copy | A build from before your kill switch never asks anything. |

## What actually holds up

1. **The server holds the code.** The loader sends key + HWID, and the server answers with the script itself, never just `true`. No valid key, nothing to run.
2. **Short-lived tokens.** Two steps: key + HWID gets a signed token that dies in a few minutes, and the token gets the script. A copied token expires fast and a copied key fails on another device.
3. **One key per user, and you can take it back.** Lock it to the first device that uses it, and let the user reset it. Ban it when it leaks.
4. **No shared or "internal" key in any client file.** That includes loaders, `getgenv()`, and keys baked into builds.
5. **Check the version on the server.** Send the build number with the key and refuse old builds. A kill switch inside the script only reaches builds that contain it.
6. **Stamp every copy.** Put the user's id into the script the server sends (as a string, not a comment, so it survives a dump). A leaked copy then points at whoever leaked it.
7. **Rate-limit and read the logs.** One key on many devices, or many keys from one IP, is a leak.

**What stays open even then:** someone with a valid key can dump the script after it loads and share the dump, and that copy runs without your server. Keep the valuable parts on the server (data, calculations), update often so dumps go stale, and ban the stamped id when a dump shows up.

## For users: is it safe to put my key in?

Yes, if the key system works like the list above:

- Your key is yours only and locked to your device, so a copy doesn't work for anyone else.
- If it leaks, reset it (Discord bot or get-key page) and the old one stops working.

Put it above the loadstring:

```lua
getgenv().SCRIPT_KEY = "your key"
loadstring(game:HttpGet("<the official loader link>"))()
```

- Don't post screenshots or loadstrings with your key in them.
- Don't paste your key into other people's scripts or "key bypass" scripts. They run unknown code on your account.
- A key is never your Roblox password or cookie. A real key system never asks for either.

## Run your own, free: Cloudflare Workers

Workers fit a key server well: the free plan gives 100,000 requests a day, there is no server to keep awake, and KV storage is free (1 GB, 100,000 reads and 1,000 writes a day).

### Setup

1. Install [Node.js](https://nodejs.org), make a folder, and put `worker.js` and `wrangler.toml` (both below) in it.
2. In that folder:
   ```
   npx wrangler login
   npx wrangler kv namespace create KEYS
   npx wrangler kv namespace create SCRIPTS
   ```
   Paste the two ids it prints into `wrangler.toml`.
3. `npx wrangler deploy`. It prints your worker URL. Put that in `loader.lua`.
4. Set the token secret (any long random string, never put it in a script):
   ```
   node -e "console.log(require('crypto').randomBytes(32).toString('base64url'))"
   npx wrangler secret put TOKEN_SECRET
   ```
5. Upload your real script. It lives only on the server, never in a public repo:
   ```
   npx wrangler kv key put "script:main" --path main.lua --binding SCRIPTS --remote
   ```
6. Give someone a key. Make a random key, write `user1.json` with `{"id":"user1"}`, then:
   ```
   node -e "console.log(require('crypto').randomBytes(20).toString('base64url'))"
   npx wrangler kv key put "key:<that random key>" --path user1.json --binding KEYS --remote
   ```
   - **Ban:** put the record again as `{"id":"user1","banned":true}`.
   - **Reset device:** put it again without `hwid`.
   - **Expiry:** add `"expires": <unix time in ms>`.
   - KV is eventually consistent, so a ban can take about a minute to reach everywhere.
7. Publish `loader.lua` anywhere public. It holds no key and no script, so it's safe to share.

Handing out keys by hand gets old fast. Next steps are a Discord bot or a shop webhook that writes the key records. If you add an admin route to the worker for that, give it its own secret.

### wrangler.toml

```toml
name = "my-keys"
main = "worker.js"
compatibility_date = "2026-12-01"

[[kv_namespaces]]
binding = "KEYS"
id = "<id from: kv namespace create KEYS>"

[[kv_namespaces]]
binding = "SCRIPTS"
id = "<id from: kv namespace create SCRIPTS>"
```

### worker.js

Tested locally against a fake KV: valid key, wrong device, unknown, banned and expired keys, and forged, garbage and expired tokens.

```js
// Minimal key server for a Roblox script, on Cloudflare Workers (free plan).
// KV namespaces: KEYS (one record per user key), SCRIPTS (the real code).
// Secret: TOKEN_SECRET (npx wrangler secret put TOKEN_SECRET).
const enc = new TextEncoder()
const TOKEN_MS = 5 * 60 * 1000 // a token dies after 5 minutes

const b64u = (bytes) => btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
const unb64u = (s) => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0))
const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: { 'content-type': 'application/json' } })

const hmacKey = (secret) =>
  crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign', 'verify'])

async function makeToken(env, payload) {
  const body = b64u(enc.encode(JSON.stringify(payload)))
  const sig = new Uint8Array(await crypto.subtle.sign('HMAC', await hmacKey(env.TOKEN_SECRET), enc.encode(body)))
  return body + '.' + b64u(sig)
}

async function readToken(env, token) {
  const [body, sig] = String(token || '').split('.')
  if (!body || !sig) return null
  try {
    const ok = await crypto.subtle.verify('HMAC', await hmacKey(env.TOKEN_SECRET), unb64u(sig), enc.encode(body))
    if (!ok) return null
    const p = JSON.parse(new TextDecoder().decode(unb64u(body)))
    return p.exp > Date.now() ? p : null
  } catch { return null }
}

export default {
  async fetch(req, env) {
    const { pathname } = new URL(req.url)
    if (req.method !== 'POST') return json({ ok: false, error: 'not found' }, 404)
    const input = await req.json().catch(() => ({}))

    // 1) the user's own key + device -> short-lived token
    if (pathname === '/auth') {
      const { key, hwid, script } = input
      if (![key, hwid, script].every((v) => typeof v === 'string' && v.length > 0 && v.length < 200))
        return json({ ok: false, error: 'bad request' }, 400)

      const rec = await env.KEYS.get('key:' + key, 'json') // { id, hwid?, expires?, banned? }
      if (!rec || rec.banned) return json({ ok: false, error: 'invalid key' }, 403)
      if (rec.expires && Date.now() > rec.expires) return json({ ok: false, error: 'key expired' }, 403)
      if (!rec.hwid) {
        rec.hwid = hwid // lock the key to the first device that uses it
        await env.KEYS.put('key:' + key, JSON.stringify(rec))
      } else if (rec.hwid !== hwid) {
        return json({ ok: false, error: 'key is locked to another device' }, 403)
      }
      // the token carries the user's id, never the key itself
      const token = await makeToken(env, { id: rec.id, hwid, script, exp: Date.now() + TOKEN_MS })
      return json({ ok: true, token })
    }

    // 2) token -> the real script (it never sits in a public file)
    if (pathname === '/script') {
      const t = await readToken(env, input.token)
      if (!t || t.hwid !== input.hwid) return json({ ok: false, error: 'bad or expired token' }, 403)
      const code = await env.SCRIPTS.get('script:' + t.script)
      if (!code) return json({ ok: false, error: 'no such script' }, 404)
      // stamp the user's id in, so a leaked copy points back at whoever leaked it
      return new Response(`local __LICENSED_TO = ${JSON.stringify(String(t.id))}\n` + code, {
        headers: { 'content-type': 'text/plain' },
      })
    }

    return json({ ok: false, error: 'not found' }, 404)
  },
}
```

The stamp line adds one top-level local. If your script is right at the 200-local limit, wrap your script in a function first.

### loader.lua

```lua
-- users put their OWN key above the loadstring:
--   getgenv().SCRIPT_KEY = "their-key"
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/<you>/<repo>/main/loader.lua"))()
local API    = "https://my-keys.<your-subdomain>.workers.dev"  -- your worker
local SCRIPT = "main"                                         -- which script to fetch

local HttpService = game:GetService("HttpService")
local request = request or http_request or (syn and syn.request)
local hwid = (gethwid and gethwid()) or game:GetService("RbxAnalyticsService"):GetClientId()
local key = getgenv().SCRIPT_KEY

local function post(path, body)
	local ok, res = pcall(request, {
		Url = API .. path,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode(body),
	})
	if not ok or not res then return nil, "can't reach the key server" end
	return res.StatusCode, res.Body
end

if type(key) ~= "string" or key == "" then
	return warn("[key] put getgenv().SCRIPT_KEY = \"your key\" above the loadstring")
end

local status, body = post("/auth", { key = key, hwid = hwid, script = SCRIPT })
if status ~= 200 then return warn("[key] " .. tostring(body)) end
local token = HttpService:JSONDecode(body).token

status, body = post("/script", { token = token, hwid = hwid })
if status ~= 200 then return warn("[key] download failed: " .. tostring(body)) end
loadstring(body)()
```

## No backend? Free options

### Hosted key systems (they run the server for you)

| Service | Free | Catch |
|---|---|---|
| [Panda Key System](https://pandauth.com/roblox-key-system) | Keys, HWID lock, ad checkpoints, Discord bot, webhooks. Can host the whole script for you. | Free quotas aren't published. Users go through ad checkpoints to get a key. |
| [Junkie (jnkie)](https://docs.jnkie.com/llms.txt) | Keys, ad-link checkpoints (Linkvertise, Work.ink, Lootlabs and more), Discord login and bot, HWID bans, key tiers, shop webhooks. | Prices aren't in the docs. Keyless mode needs 100 checkpoint-made keys first. Set each script to key-protected, not public, or its link serves to anyone. |
| [KeyAuth](https://keyauth.cc/pricing) (Tester plan) | Free forever: 1 app, 10 users, HWID lock, tokens. | Built for desktop apps, not Roblox, and only 10 users. Paid plans from $2.99/month. |

These are stronger than a homemade check, but their check also runs inside obfuscated code on the user's PC, so they aren't unbreakable. Public bypass tools exist for the popular ones, mostly aimed at the ad checkpoints.

### Free hosting for your own backend

| Host | Free | Catch |
|---|---|---|
| [Cloudflare Workers](https://developers.cloudflare.com/workers/platform/pricing/) | 100,000 requests/day, 10 ms CPU per request, KV 1 GB | Over a daily limit, requests fail until 00:00 UTC. |
| [Oracle Cloud Always Free](https://docs.oracle.com/iaas/Content/FreeTier/resourceref.htm) | 2 small AMD VMs, plus Arm VMs up to 2 OCPUs and 12 GB total, always on | You run and patch the server yourself. Oracle can reclaim VMs that sit idle for 7 days. |
| [Render](https://render.com/articles/platforms-with-a-real-free-tier-for-developers-in-2026) | 750 hours/month of web service | Sleeps after 15 minutes idle and takes about a minute to wake, which a loader will hit. Free Postgres is deleted after 30 days. |
| [Railway](https://gregale.dev/articles/free-backend-hosting-tiers-compared) | $5 the first month, then $1 a month in credit | Services pause when the credit runs out. |
| Your own PC + Cloudflare Tunnel | Free | The PC has to stay on. |
| Fly.io | | Needs a card. Sources disagree on whether new accounts get any free allowance at all. |
| [Deno Deploy](https://deno.com/pricing) | 1M requests/month | Shutting down in April 2027. Don't start there. |

## Sources

- [Cloudflare Workers pricing and free limits](https://developers.cloudflare.com/workers/platform/pricing/)
- [Wrangler KV commands](https://developers.cloudflare.com/workers/wrangler/commands/kv)
- [Oracle Always Free resources](https://docs.oracle.com/iaas/Content/FreeTier/resourceref.htm)
- [Render: platforms with a real free tier (Apr 2026)](https://render.com/articles/platforms-with-a-real-free-tier-for-developers-in-2026)
- [Gregale: free backend hosting compared (Dec 2026)](https://gregale.dev/articles/free-backend-hosting-tiers-compared)
- [Deno Deploy pricing](https://deno.com/pricing)
- [Panda Key System](https://pandauth.com/roblox-key-system)
- [jnkie docs](https://docs.jnkie.com/llms.txt) and [keyless setup](https://docs.jnkie.com/roblox-sdk/keyless-setup)
- [KeyAuth pricing](https://keyauth.cc/pricing)
