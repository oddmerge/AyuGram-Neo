// @id link-cleaner
// @name Link Cleaner
// @version 1.0
// @author AyuGram
// @description Removes tracking parameters (utm_*, fbclid, gclid, igshid and similar) from links before they are sent.
// @permissions messages.intercept
// @categories text, privacy

const ALWAYS = /^(utm_[a-z0-9_]+|fbclid|gclid|dclid|gbraid|wbraid|msclkid|igshid|yclid|mc_eid|mc_cid|_hsenc|_hsmi|vero_id|oly_enc_id|oly_anon_id)$/i;
const SHARE_HOSTS = /^https?:\/\/(?:[a-z0-9-]+\.)*(?:youtu\.be|youtube\.com|spotify\.com)\//i;

function isTracking(name, url) {
  return ALWAYS.test(name) || (name === "si" && SHARE_HOSTS.test(url));
}

function cleanUrl(url) {
  const hash = url.indexOf("#");
  const fragment = hash >= 0 ? url.slice(hash) : "";
  const head = hash >= 0 ? url.slice(0, hash) : url;
  const question = head.indexOf("?");
  if (question < 0) {
    return url;
  }
  const kept = head.slice(question + 1).split("&").filter((part) => part && !isTracking(part.split("=")[0], head));
  return head.slice(0, question) + (kept.length ? "?" + kept.join("&") : "") + fragment;
}

function cleanText(text) {
  return text.replace(/https?:\/\/[^\s<>"]+/gi, (match) => {
    // Punctuation that ends a sentence is not part of the link.
    const tail = (match.match(/[.,;:!?)\]]+$/) || [""])[0];
    return cleanUrl(match.slice(0, match.length - tail.length)) + tail;
  });
}

wg.intercept("message.beforeSend", (message) => {
  const cleaned = cleanText(message.text);
  return cleaned === message.text ? wg.HookResult.continue() : wg.HookResult.modify({ text: cleaned });
});
