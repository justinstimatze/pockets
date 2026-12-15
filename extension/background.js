// Passes what the content script reports to the pockets native host, and returns the host's answer.
//
// A value is sent on only if a rule for the sending page's own URL matches the whole value; the
// vendor sent to the host is that rule's, never one the page side named. Only a tab's top frame is
// listened to, so a frame cannot report a tab clean while its page still shows a key. The value is
// never logged.
/* global POCKETS_RULES, importScripts */
importScripts("rules.js");
const HOST = "io.github.justinstimatze.pockets";

const vendorFor = (pageUrl, value) => {
  let url;
  try { url = new URL(pageUrl); } catch { return null; }
  for (const r of POCKETS_RULES) {
    if (!r.hosts.includes(url.hostname) || (r.path && !r.path.test(url.pathname))) continue;
    if (new RegExp(`^(?:${r.pattern.source})$`).test(value)) return r.vendor;
  }
  return null;
};

const ask = (message, fallback, reply) => {
  chrome.runtime.sendNativeMessage(HOST, message, (answer) => {
    if (chrome.runtime.lastError) reply({ ...fallback, reason: chrome.runtime.lastError.message });
    else reply(answer || { ...fallback, reason: "no answer from the pockets host" });
  });
  return true; // the reply is sent asynchronously
};

chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  if (!sender.tab || sender.frameId !== 0 || !msg) return false;
  const tab = sender.tab.id;
  if (msg.clean === true) {
    return ask({ clean: true, fresh: msg.fresh === true, tab }, { guarded: true }, reply);
  }
  if (typeof msg.value !== "string") return false;
  const vendor = vendorFor(sender.url, msg.value);
  if (!vendor) { reply({ stored: false, reason: "no rule for this page matches the value" }); return false; }
  return ask({ value: msg.value, vendor, tab }, { stored: false }, reply);
});
