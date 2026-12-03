// @id keyword-alert
// @name Keyword Alert
// @version 1.0
// @author AyuGram
// @description Shows a notification when a new message contains one of your words. Edit the words from a message's menu.
// @permissions messages.read notifications ui.inject
// @categories notifications

const KEY = "words";
const MAX_WORDS = 50;

const words = () => wg.kv.get(KEY) || [];

wg.events.on("message.received", (message) => {
  const text = String(message.text || "");
  const lower = text.toLowerCase();
  const hit = words().find((word) => lower.includes(word));
  if (hit) {
    // A failed notification is already written to the plugin's log; nothing more to do about it here.
    wg.notifications.show({ title: "“" + hit + "”", body: text.slice(0, 200) }).catch(() => {});
  }
});

wg.menu.addItem({ id: "add", title: "Watch a word…", hookName: "add", locations: ["message"] });
wg.menu.addItem({ id: "edit", title: "Watched words…", hookName: "edit", locations: ["message"] });

wg.on("add", async () => {
  const value = await wg.ui.prompt("Watch a word", { placeholder: "word or phrase" });
  const word = String(value || "").trim().toLowerCase();
  if (!word) {
    return;
  }
  const list = words();
  if (!list.includes(word)) {
    wg.kv.set(KEY, list.concat(word).slice(-MAX_WORDS));
  }
  wg.ui.toast("Watching “" + word + "”");
});

wg.on("edit", async () => {
  const value = await wg.ui.prompt("Watched words", { value: words().join(", "), placeholder: "word, another word" });
  if (value === null || value === undefined) {
    return;
  }
  const list = String(value).split(",").map((word) => word.trim().toLowerCase()).filter(Boolean);
  wg.kv.set(KEY, Array.from(new Set(list)).slice(0, MAX_WORDS));
});
