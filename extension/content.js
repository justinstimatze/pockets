// Watches an allowlisted vendor page for a key that matches its rule. Each new match is sent once
// to the background worker. The native host keeps it only while `pockets catch` is armed for this
// tab, so a key already on the page before the catch was armed is refused and is never sent again.
// Once the host has a key, every copy of it on the page (text, form values and attributes) is
// replaced with a note saying where it went.
//
// It also reports when the page shows no key: once when the page loads, and when the last key on it
// is masked. The host lifts the tab's guard on that report, so the agent can read the page again.
// While the host answers that the tab is still guarded, the report is repeated every 2 s.
/* global POCKETS_RULES */
(() => {
  const rules = POCKETS_RULES.filter(
    (r) => r.hosts.includes(location.hostname) && (!r.path || r.path.test(location.pathname)));
  if (rules.length === 0) return;
  const MAX_SENT = 20; // a page cannot make the extension start more host processes than this

  const sent = new Set(); // values already sent, whatever the answer
  const saved = new Map(); // value -> pocket name
  let dirty = null; // whether the page showed a key at the last scan; null before the first
  let pinging = false;

  const mask = (text) => {
    for (const [value, name] of saved) text = text.split(value).join(`[saved to pockets as ${name}]`);
    return text;
  };

  const maskPage = () => {
    if (saved.size === 0 || !document.body) return;
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    for (let n = walker.nextNode(); n; n = walker.nextNode()) {
      const m = mask(n.nodeValue);
      if (m !== n.nodeValue) n.nodeValue = m;
    }
    for (const el of document.body.querySelectorAll("*")) {
      if ("value" in el && typeof el.value === "string") {
        const m = mask(el.value);
        if (m !== el.value) el.value = m;
      }
      for (const a of el.attributes) {
        const m = mask(a.value);
        if (m !== a.value) el.setAttribute(a.name, m);
      }
    }
  };

  // Every rule match in the page's visible text and in form fields a person can see.
  const matches = () => {
    const texts = [document.body ? document.body.innerText : ""];
    for (const el of document.querySelectorAll("input, textarea")) {
      if (el.type !== "hidden" && el.getClientRects().length > 0) texts.push(el.value);
    }
    const found = new Set();
    for (const text of texts) {
      for (const r of rules) for (const m of text.matchAll(r.pattern)) found.add(m[0]);
    }
    return found;
  };

  const report = (fresh) => {
    if (pinging) return;
    pinging = true;
    const go = (f) => chrome.runtime.sendMessage({ clean: true, fresh: f }, (reply) => {
      if (chrome.runtime.lastError || !reply || !reply.guarded) { pinging = false; return; }
      setTimeout(() => { if (dirty) pinging = false; else go(false); }, 2000);
    });
    go(fresh);
  };

  const send = (value) => {
    sent.add(value);
    chrome.runtime.sendMessage({ value }, (reply) => {
      if (chrome.runtime.lastError || !reply || !reply.stored) return;
      saved.set(value, reply.name);
      scan();
    });
  };

  const scan = () => {
    maskPage();
    const found = matches();
    for (const v of found) if (!sent.has(v) && sent.size < MAX_SENT) send(v);
    const now = found.size > 0;
    if (!now && dirty !== false) report(dirty === null);
    dirty = now;
  };

  let timer = null;
  const soon = () => { if (!timer) timer = setTimeout(() => { timer = null; scan(); }, 150); };
  new MutationObserver(soon).observe(document.documentElement,
    { childList: true, subtree: true, characterData: true });
  // Some pages set an input's value without changing the DOM, which the observer cannot see.
  setInterval(scan, 1000);
  scan();
})();
