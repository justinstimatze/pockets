// Checks every rule compiles, that rules find the keys they are for, and that they skip masked keys
// and text that is not a key. Run with node (make test does).
const fs = require("fs");
const path = require("path");
const dir = path.join(__dirname, "..");
// eslint-disable-next-line no-eval
eval(fs.readFileSync(path.join(dir, "rules.generated.js"), "utf8") + fs.readFileSync(path.join(dir, "rules.js"), "utf8")
  + ";globalThis.R = POCKETS_RULES; globalThis.forUrl = pocketsRulesFor; globalThis.key = pocketsKey;");
let fails = 0;
const check = (name, got, want) => {
  if (got === want) console.log(`ok   ${name}`);
  else { console.log(`FAIL ${name}: got ${got} want ${want}`); fails++; }
};
const rnd = (n, chars) => Array.from({ length: n }, (_, i) => chars[(i * 7 + 3) % chars.length]).join("");
const A = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
const found = (url, text) => {
  const out = [];
  for (const r of forUrl(new URL(url))) for (const m of text.matchAll(r.pattern)) out.push([r.id, key(r, m)]);
  return out;
};
const finds = (name, url, value, id) => {
  const f = found(url, `Your new key: ${value} (shown once)`);
  check(name, f.some(([i, v]) => i === id && v === value), true);
};
check("rules have unique ids", new Set(R.map((r) => r.id)).size, R.length);
finds("anthropic key", "https://platform.claude.com/settings/keys", `sk-ant-api03-${rnd(93, A)}AA`, "anthropic-api-key");
finds("npm token on any site", "https://example.com/", `npm_${rnd(36, A)}`, "npm-access-token");
finds("github fine-grained token", "https://github.com/settings/tokens", `github_pat_${rnd(82, A)}`, "github-fine-grained-pat");
finds("groq key", "https://console.groq.com/keys", `gsk_${rnd(52, A)}`, "groq-api-key");
finds("mistral key on its key page", "https://admin.mistral.ai/organization/api-keys", rnd(45, A + "_"), "mistral-api-key");
check("no mistral rule off its key page", found("https://example.com/", rnd(45, A + "_")).length, 0);
check("a masked key is not found", found("https://platform.claude.com/", "sk-ant-api03-…abcd").length, 0);
check("prose is not found", found("https://example.com/", "The quick brown fox jumps over the lazy dog 1234567890.").length, 0);
check("a commit id off GitHub's app page is not found", found("https://github.com/x/y/commit/1", "0123456789abcdef0123456789abcdef01234567").length, 0);
check("vault's old token form is not a rule", found("https://example.com/", "s.abcdefghijklmnopqrstuvwx").length, 0);
finds("vault service token", "https://example.com/", `hvs.${rnd(95, A)}`, "vault-service-token");
check("shell syntax after a prefix is not a key", found("https://evil.example/", '"secret_key" => "sk_$(id>x)aaaaaaaaaaaaaaaaaaaaaa"').length, 0);
console.log(fails === 0 ? "all passed" : `${fails} failed`);
process.exit(fails === 0 ? 0 : 1);
