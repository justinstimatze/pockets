// Watches an allowlisted vendor page for a key that matches its rule, sends each new match to the
// background worker, and once a pocket has it, replaces the key on the page with a note saying
// where it went, so a later screenshot of the page shows no key.
//
// It sends every match it sees; the native host keeps one only while `pockets catch` is armed and
// drops the rest. Nothing is kept here except when each value was last sent.
/* global POCKETS_RULES */
(() => {
  const rules = POCKETS_RULES.filter(
    (r) => r.hosts.includes(location.hostname) && (!r.path || r.path.test(location.pathname)));
  if (rules.length === 0) return;
  const RETRY_MS = 3000;

  const sentAt = new Map(); // value -> when it was last sent
  const saved = new Map(); // value -> pocket name

  const mask = (text) => {
    for (const [value, name] of saved) text = text.split(value).join(`[saved to pockets as ${name}]`);
    return text;
  };

  const maskPage = () => {
    if (saved.size === 0) return;
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    for (let n = walker.nextNode(); n; n = walker.nextNode()) {
      const m = mask(n.nodeValue);
      if (m !== n.nodeValue) n.nodeValue = m;
    }
    for (const el of document.querySelectorAll("input, textarea")) {
      const m = mask(el.value);
      if (m !== el.value) el.value = m;
    }
  };

  const send = (value, vendor) => {
    sentAt.set(value, Date.now());
    chrome.runtime.sendMessage({ value, vendor, origin: location.origin }, (reply) => {
      if (chrome.runtime.lastError || !reply) return;
      if (reply.stored) {
        saved.set(value, reply.name);
        maskPage();
      }
      // Not armed or refused: the value is sent again after RETRY_MS, so arming a catch after
      // the key is already on screen still works.
    });
  };

  const scan = () => {
    // Read the page with the extension's masking already applied, so a saved key is not resent.
    const texts = [document.body ? document.body.innerText : ""];
    for (const el of document.querySelectorAll("input, textarea")) texts.push(el.value);
    for (const text of texts) {
      for (const r of rules) {
        for (const m of text.matchAll(r.pattern)) {
          const at = sentAt.get(m[0]);
          if (!saved.has(m[0]) && (at === undefined || Date.now() - at > RETRY_MS)) send(m[0], r.vendor);
        }
      }
    }
    maskPage();
  };

  let timer = null;
  const soon = () => { if (!timer) timer = setTimeout(() => { timer = null; scan(); }, 150); };
  new MutationObserver(soon).observe(document.documentElement,
    { childList: true, subtree: true, characterData: true });
  // Some pages set an input's value without changing the DOM, which the observer cannot see.
  setInterval(scan, 1000);
  scan();
})();
