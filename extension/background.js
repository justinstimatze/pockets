// Keeps one connection to the pockets native host open, scans only the tabs the host names, and
// passes what the content script finds back to the host.
//
// The host sends {"watch": [{tab, armed}]}: the tabs with a catch armed or a guard up. The content
// script is put into each such tab, and into each page that loads in it, and told to stop when the
// tab leaves the list. No other tab is read.
//
// A value is sent on only from a watched tab, and only if a rule for that tab's page matches the
// whole value; the rule's id is sent with it, never a vendor the page side named. Only a tab's top
// frame is listened to, so a frame cannot report a tab clean while its page still shows a key. The
// value is never logged.
/* global importScripts, pocketsRulesFor, pocketsKey */
importScripts("rules.generated.js", "rules.js");
const HOST = "io.github.justinstimatze.pockets";
const FILES = ["rules.generated.js", "rules.js", "content.js"];

let port = null;
let retry = 1000;
let nextId = 1;
const pending = new Map(); // request id -> callback
let watched = new Map(); // tab id -> when its catch was armed, in seconds (0: only guarded)

// Puts the content script into a tab, unless this page already has it, and starts it. fresh says
// the page has just loaded.
const starting = new Map(); // tab id -> the start in progress there
const start = (tab, fresh) => {
  // onUpdated fires several times per load: one start at a time per tab, or two could both inject.
  const prev = starting.get(tab) || Promise.resolve();
  const next = prev.then(() => startNow(tab, fresh));
  starting.set(tab, next);
  next.finally(() => { if (starting.get(tab) === next) starting.delete(tab); });
  return next;
};
const startNow = async (tab, fresh) => {
  try {
    const [{ result: loaded }] = await chrome.scripting.executeScript(
      { target: { tabId: tab }, func: () => typeof window.__pocketsCatch === "object" });
    if (!loaded) await chrome.scripting.executeScript({ target: { tabId: tab }, files: FILES });
    const armed = watched.get(tab) || 0;
    const reply = await chrome.tabs.sendMessage(tab, { start: true, armed, fresh });
    // The content script has looked at the page; pockets catch waits for this before saying armed.
    if (armed > 0 && reply && reply.scanning && port) port.postMessage({ scanning: true, tab, id: nextId++ });
  } catch {
    // The tab is gone, or shows a page no extension may read, such as chrome://.
  }
};

const onHost = (msg) => {
  // pockets reload-extension: reread the extension's files from disk, as after a git pull.
  if (msg.reload === true) { chrome.runtime.reload(); return; }
  if (Array.isArray(msg.watch)) {
    const next = new Map(msg.watch.map((w) => [w.tab, w.armed]));
    for (const [tab, armed] of next) if (watched.get(tab) !== armed) { watched.set(tab, armed); start(tab, false); }
    for (const tab of watched.keys()) {
      if (!next.has(tab)) chrome.tabs.sendMessage(tab, { stop: true }).catch(() => {});
    }
    watched = next;
  } else if (pending.has(msg.id)) {
    pending.get(msg.id)(msg);
    pending.delete(msg.id);
  }
};

const connect = () => {
  port = chrome.runtime.connectNative(HOST);
  const opened = Date.now();
  port.onMessage.addListener(onHost);
  port.onDisconnect.addListener(() => {
    void chrome.runtime.lastError; // read, so Chrome does not log it as unchecked
    port = null;
    // A host that exits at once (no jq, say) is retried ever more slowly; one that ran a while, at once.
    if (Date.now() - opened > 10000) retry = 1000;
    for (const tab of watched.keys()) chrome.tabs.sendMessage(tab, { stop: true }).catch(() => {});
    for (const cb of pending.values()) cb(null);
    pending.clear();
    watched = new Map();
    setTimeout(() => { if (!port) connect(); }, retry);
    retry = Math.min(retry * 2, 60000);
    // A stopped worker loses that timer; an alarm wakes it to try again.
    chrome.alarms.create("reconnect", { delayInMinutes: 1 });
  });
};
connect();
chrome.alarms.onAlarm.addListener((a) => { if (a.name === "reconnect" && !port) connect(); });
// Listened to only so that Chrome starts the worker, and with it the host, when it starts.
chrome.runtime.onStartup.addListener(() => {});

// A page that finished loading is new, so its first report may lift a guard that waits for one. Any
// other update retries a start that failed while the tab was busy; start does nothing twice.
chrome.tabs.onUpdated.addListener((tab, info) => {
  if (watched.has(tab)) start(tab, info.status === "complete");
});

const ask = (message, fallback, reply) => {
  if (!port) { reply({ ...fallback, reason: "not connected to the pockets host" }); return false; }
  const id = nextId++;
  pending.set(id, (answer) => reply(answer || { ...fallback, reason: "no answer from the pockets host" }));
  port.postMessage({ ...message, id });
  return true; // the reply is sent asynchronously
};

chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  if (!sender.tab || sender.frameId !== 0 || !msg) return false;
  const tab = sender.tab.id;
  if (!watched.has(tab)) { reply({ stored: false, guarded: false, reason: "tab not watched" }); return false; }
  if (msg.clean === true) return ask({ clean: true, fresh: msg.fresh === true, tab }, { guarded: true }, reply);
  if (typeof msg.value !== "string") return false;
  let url;
  try { url = new URL(sender.url); } catch { return false; }
  const rule = pocketsRulesFor(url).find((r) => {
    const m = new RegExp(r.pattern.source, r.pattern.flags.replace("g", "")).exec(msg.value);
    return m && pocketsKey(r, m) === msg.value;
  });
  if (!rule) { reply({ stored: false, reason: "no rule for this page matches the value" }); return false; }
  return ask({ value: msg.value, rule: rule.id, tab }, { stored: false }, reply);
});
