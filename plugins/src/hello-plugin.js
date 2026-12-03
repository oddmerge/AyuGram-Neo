// @id hello-plugin
// @name Hello Plugin
// @version 1.0
// @author AyuGram
// @description A small example for plugin authors: a message menu item that counts how often it was used.
// @permissions ui.inject
// @categories example, developer

// The header above is the manifest. `wg` is the plugin API; see plugins/README.md for everything it offers.

wg.menu.addItem({ id: "hello", title: "Say hello", hookName: "hello", locations: ["message"] });

// The menu item calls the hook with the message it was opened on.
wg.on("hello", (message) => {
  const taps = (wg.kv.get("taps") || 0) + 1;
  wg.kv.set("taps", taps);
  wg.system.haptic("success");
  wg.ui.toast("Hello! Used " + taps + (taps === 1 ? " time" : " times") + ", message " + message.messageId);
});
