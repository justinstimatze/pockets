// Put into a tab by the background worker while a catch is armed for it or its guard is up, and
// into each page that loads in it meanwhile. It looks for a key matching a rule for this page.
//
// A key already on the page before the catch was armed is never sent: when this page loaded before
// the arming (or no catch is armed), the keys of the first scan are noted and skipped. Each other
// key is sent once; the host keeps it only while the catch is armed. Once the host has a key, every
// copy of it on the page (text, form values and attributes) is replaced with a note saying where it
// went.
//
// It also reports when the page shows no key: at the first scan, and when the last key on it is
// masked. The host lifts the tab's guard on that report. While the host answers that the tab is
// still guarded, the report is repeated every 2 s.
/* global pocketsRulesFor, pocketsKey */
if (typeof window.__pocketsCatch !== "object") {
  window.__pocketsCatch = (() => {
    const MAX_SENT = 20; // a page cannot make the extension send more than this
    const sent = new Set(); // values sent
    const skipped = new Set(); // values seen before the arming
    const saved = new Map(); // value -> pocket name
    let dirty = null; // whether the page showed a key at the last scan; null before the first
    let fresh = false; // whether the first scan's report may say the page has just loaded
    let baseline = false; // whether the first scan's keys predate the arming
    let pinging = false;
    let freshPending = false; // a start message said this page has just loaded
    let running = false;
    let interval = null;
    let timer = null;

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
      // Read each time: a page can change its path without loading, and some rules are per path.
      const rules = pocketsRulesFor(location);
      for (const text of texts) {
        for (const r of rules) {
          for (const m of text.matchAll(r.pattern)) { const k = pocketsKey(r, m); if (k) found.add(k); }
        }
      }
      return found;
    };

    // A report says "fresh" if this page has been called fresh by any start message so far.
    const report = (isFresh) => {
      if (isFresh) freshPending = true;
      if (pinging) return;
      pinging = true;
      const go = () => chrome.runtime.sendMessage({ clean: true, fresh: freshPending }, (reply) => {
        if (chrome.runtime.lastError || !reply || !reply.guarded || !running) { pinging = false; return; }
        setTimeout(() => { if (dirty || !running) pinging = false; else go(); }, 2000);
      });
      go();
    };

    const send = (value) => {
      sent.add(value);
      chrome.runtime.sendMessage({ value }, (reply) => {
        // Nobody decided on it (the worker restarted, the host is down or did not answer): try it
        // again at the next scan. A value the host refused stays sent.
        const transient = ["tab not watched", "not connected to the pockets host", "no answer from the pockets host"];
        if (chrome.runtime.lastError || !reply || transient.includes(reply.reason)) { sent.delete(value); return; }
        if (!reply.stored) return;
        saved.set(value, reply.name);
        scan();
      });
    };

    const scan = () => {
      if (!running) return;
      maskPage();
      const found = matches();
      if (dirty === null && baseline) for (const v of found) skipped.add(v);
      for (const v of found) if (!sent.has(v) && !skipped.has(v) && sent.size < MAX_SENT) send(v);
      const now = found.size > 0;
      if (!now && dirty !== false) report(dirty === null && fresh);
      dirty = now;
    };

    const soon = () => { if (!timer) timer = setTimeout(() => { timer = null; scan(); }, 150); };
    const observer = new MutationObserver(soon);

    chrome.runtime.onMessage.addListener((msg, _sender, reply) => {
      if (msg && msg.start) {
        // A page that loaded before the catch was armed may already show keys put there by
        // anyone; they are skipped. armed 0 means no catch, only a guard.
        baseline = msg.armed === 0 || performance.timeOrigin / 1000 < msg.armed;
        if (!running) {
          fresh = msg.fresh === true;
          running = true;
          observer.observe(document.documentElement, { childList: true, subtree: true, characterData: true });
          // Some pages set an input's value without changing the DOM, which the observer cannot see.
          interval = setInterval(scan, 1000);
          scan();
        }
        // Chrome may start the script while the page is loading, and say it has loaded only later.
        if (msg.fresh === true && dirty === false) report(true);
        reply({ scanning: true });
      } else if (msg && msg.stop) {
        running = false;
        observer.disconnect();
        clearInterval(interval);
      }
    });
    return {};
  })();
}
