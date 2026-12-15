// Where to look for a newly shown key. The extension scans a tab only while a catch is armed for
// it (or its guard is up), so a rule needs no list of sites unless its key has no prefix.
//
// Most rules come from gitleaks (rules.generated.js, made by gen-rules.py). The ones below are
// written here: keys gitleaks has no rule for, or matches only beside a keyword, and the local
// test key. A rule with hosts (and a path) runs only on those pages; one without runs anywhere.
// Each pattern must match only a full key, not the masked form a vendor shows for an old one
// ("sk-ant-api03-…abcd"). A rule's id names it to `pockets catch --vendor`, which also takes the
// part of an id before a dash: --vendor github covers github-pat and github-oauth-client-secret.
/* global POCKETS_GITLEAKS */
/* exported POCKETS_RULES */
const POCKETS_RULES = [
  // Formats from trufflehog's detectors for these providers (pkg/detectors/<name>/<name>.go).
  { id: "groq-api-key", pattern: /\bgsk_[a-zA-Z0-9]{52}\b/g },
  { id: "openrouter-api-key", pattern: /\bsk-or-v1-[0-9a-f]{64}\b/g },
  { id: "replicate-api-token", pattern: /\br8_[0-9A-Za-z_-]{37}\b/g },
  // gitleaks' vault-service-token, without its older s. form, which matches ordinary code.
  { id: "vault-service-token", pattern: /\bhvs\.[\w-]{90,120}(?![\w-])/g },
  { id: "xai-api-key", pattern: /\bxai-[0-9a-zA-Z_]{80}\b/g },
  // From the key's published prefix.
  { id: "google-oauth-client-secret", pattern: /\bGOCSPX-[\w-]{28}\b/g },
  { id: "axiom-token", pattern: /\bxa[ap]t-[a-f0-9-]{36}\b/g },
  { id: "tailscale-key", pattern: /\btskey-[a-z]+-[A-Za-z0-9]+-[A-Za-z0-9]{20,}\b/g },
  // No prefix, so only the vendor's key page is searched. A GitHub OAuth app's client secret is
  // 40 hex digits, like a commit id. Older Mistral keys are 32 letters and digits; newer ones are
  // 45 characters and include underscores.
  { id: "github-oauth-client-secret", hosts: ["github.com"],
    path: /^\/(?:organizations\/[^/]+\/)?settings\/applications\/\d+/,
    pattern: /\b[0-9a-f]{40}\b/g },
  { id: "mistral-api-key", hosts: ["admin.mistral.ai", "console.mistral.ai"], path: /api-keys/,
    pattern: /\b(?:[A-Za-z0-9]{32}|[A-Za-z0-9_]{45})\b/g },
  { id: "cloudflare-api-token", hosts: ["dash.cloudflare.com"], path: /api-tokens/,
    pattern: /\b[A-Za-z0-9_-]{40}\b/g },
  // A local test page, so the whole path can be exercised without minting a real key.
  { id: "test-key", hosts: ["127.0.0.1", "localhost"], pattern: /\bpockets-test-[A-Za-z0-9]{24}\b/g },
  ...POCKETS_GITLEAKS.map((r) => ({ id: r.id, pattern: new RegExp(r.source, "g"), group: r.group })),
];

// The rules that apply to a page.
const pocketsRulesFor = (url) => POCKETS_RULES.filter((r) =>
  (!r.hosts || r.hosts.includes(url.hostname)) && (!r.path || r.path.test(url.pathname)));

// The key a match holds: the rule's group, or the whole match.
const pocketsKey = (r, m) => m[r.group || 0];
