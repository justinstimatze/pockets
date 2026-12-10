// Passes a key found by the content script to the pockets native host and returns its answer
// ({stored, name} or {stored: false, reason}). The key itself is never logged.
const HOST = "io.github.justinstimatze.pockets";

chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  if (!sender.tab || typeof msg.value !== "string") return false;
  chrome.runtime.sendNativeMessage(
    HOST, { value: msg.value, vendor: msg.vendor, origin: msg.origin, tab: sender.tab.id },
    (answer) => {
      if (chrome.runtime.lastError) reply({ stored: false, reason: chrome.runtime.lastError.message });
      else reply(answer || { stored: false, reason: "no answer from the pockets host" });
    });
  return true; // the reply is sent asynchronously
});
