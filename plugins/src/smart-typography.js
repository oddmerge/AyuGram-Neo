// @id smart-typography
// @name Smart Typography
// @version 1.0
// @author AyuGram
// @description Turns "..." into an ellipsis, " - " into a dash and runs of spaces into one. Code and links are left alone.
// @permissions messages.intercept
// @categories text

// Inline code, code blocks and links come back from split() at the odd positions and are passed through untouched.
const PROTECTED = /(```[\s\S]*?```|`[^`\n]*`|https?:\/\/\S+)/g;

function polish(text) {
  return text.split(PROTECTED).map((part, index) => {
    if (index % 2 === 1) {
      return part;
    }
    return part
      .replace(/\.{3}/g, "…")
      .replace(/(\S) +- +/g, "$1 — ")
      .replace(/(\S) {2,}/g, "$1 ");
  }).join("");
}

wg.intercept("message.beforeSend", (message) => {
  const polished = polish(message.text);
  return polished === message.text ? wg.HookResult.continue() : wg.HookResult.modify({ text: polished });
});
