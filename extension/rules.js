// Where to look for a newly shown key, per vendor. A rule matches on the page's host and,
// optionally, its path; its pattern is matched against the page's visible text and form values.
// Each pattern must match only a full key: the masked forms vendors show for old keys
// ("sk-ant-api03-…abcd") must not match.
//
// Patterns marked "gitleaks" are taken from gitleaks' config/gitleaks.toml (MIT licence,
// https://github.com/gitleaks/gitleaks). The others are written here from the key's published
// prefix, and a path limits the ones that have no prefix.
/* exported POCKETS_RULES */
const POCKETS_RULES = [
  { vendor: "anthropic", hosts: ["platform.claude.com", "console.anthropic.com"],
    pattern: /\bsk-ant-(?:api03|admin01)-[a-zA-Z0-9_-]{93}AA\b/g }, // gitleaks
  { vendor: "openai", hosts: ["platform.openai.com"],
    pattern: /\bsk-(?:proj|svcacct|admin)-(?:[A-Za-z0-9_-]{74}|[A-Za-z0-9_-]{58})T3BlbkFJ(?:[A-Za-z0-9_-]{74}|[A-Za-z0-9_-]{58})\b/g }, // gitleaks
  { vendor: "github", hosts: ["github.com"],
    pattern: /\b(?:ghp_[0-9a-zA-Z]{36}|github_pat_\w{82})\b/g }, // gitleaks
  // An OAuth app's client secret is 40 hex digits with no prefix; commit ids look the same, so
  // only the OAuth app settings pages are searched.
  { vendor: "github", hosts: ["github.com"],
    path: /^\/(?:organizations\/[^/]+\/)?settings\/applications\/\d+/,
    pattern: /\b[0-9a-f]{40}\b/g },
  { vendor: "huggingface", hosts: ["huggingface.co"],
    pattern: /\b(?:hf_|api_org_)[a-zA-Z]{34}\b/g }, // gitleaks
  { vendor: "linear", hosts: ["linear.app"],
    pattern: /\blin_api_[a-zA-Z0-9]{40}\b/g }, // gitleaks
  { vendor: "google", hosts: ["console.cloud.google.com"],
    pattern: /\b(?:AIza[\w-]{35}|GOCSPX-[\w-]{28})\b/g }, // AIza: gitleaks; GOCSPX: client secret prefix
  { vendor: "axiom", hosts: ["app.axiom.co"],
    pattern: /\bxa[ap]t-[a-f0-9-]{36}\b/g },
  { vendor: "tailscale", hosts: ["login.tailscale.com"],
    pattern: /\btskey-[a-z]+-[A-Za-z0-9]+-[A-Za-z0-9]{20,}\b/g },
  // Mistral and Cloudflare keys have no prefix, so only their key pages are searched.
  // Older Mistral keys are 32 letters and digits; newer ones are 45 characters and include
  // underscores.
  { vendor: "mistral", hosts: ["admin.mistral.ai", "console.mistral.ai"], path: /api-keys/,
    pattern: /\b(?:[A-Za-z0-9]{32}|[A-Za-z0-9_]{45})\b/g },
  { vendor: "cloudflare", hosts: ["dash.cloudflare.com"], path: /api-tokens/,
    pattern: /\b[A-Za-z0-9_-]{40}\b/g },
  // A local test page, so the whole path can be exercised without minting a real key.
  { vendor: "test", hosts: ["127.0.0.1", "localhost"],
    pattern: /\bpockets-test-[A-Za-z0-9]{24}\b/g },
];
