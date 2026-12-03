# AyuGram plugins

A plugin is one JavaScript file that runs inside AyuGram (JavaScriptCore, one private thread per plugin). It can react to
events, change the text of a message before it is sent, add items to the message menu, store small amounts of data and,
if it asks for it, send messages, show notifications and reach the domains it names.

The plugins in `src/` are ready to use and double as examples:

| Plugin | What it does |
| --- | --- |
| `link-cleaner.js` | Removes tracking parameters (`utm_*`, `fbclid`, `gclid`, …) from links you send. |
| `smart-typography.js` | `...` → `…`, ` - ` → ` — `, runs of spaces → one. Code and links stay as typed. |
| `keyword-alert.js` | Notifies you when a new message contains one of your words. |
| `hello-plugin.js` | The smallest useful example: a message menu item with a counter. |
| `appearance-pack.js` | Extra appearance: app font, square avatars, your own glass, the classic interface without glass, Interface 2.0 and the MAX look. This file is the plugin (the build copies it into the app, so installing it needs no network). iOS cannot load code from a plugin, so the drawing it unlocks is native code inside AyuGram that stays dormant until the plugin is installed and on; its settings open from the plugin's row (Plugins, tap the row, Settings). |

## Install a plugin

* From a file or a link: AyuGram settings > Advanced > Plugins. A plugin is a `.js` file, or a `.plugin`/`.zip` package with
  `plugin.json` and `main.js`. Holding a plugin file in a chat installs it from there too.
* From a catalog: AyuGram settings > Advanced > Plugin catalog > add a repository, pick a plugin. The file is checked
  against the checksum in the index, then the install dialog shows what the plugin itself asks for.
* From the third-party marketplace: the first row of the same screen. It is somebody else's server, so the
  first time you are warned that it sees your IP address and what you open; plugins there were written by other people.

### Links

* `ayugram://plugin` opens the plugin list.
* `ayugram://plugin/appearance` installs the extra appearance plugin (it is bundled, no network), turns it on if it is
  off, or opens its settings if it is on.
* `ayugram://plugin?url=https://example.com/my-plugin.js` downloads a plugin from that https address and shows the
  install dialog. Share this link to let people install your plugin with one tap.

## The manifest

The comments at the top of the file are the manifest:

```js
// @id my-plugin                 lowercase letters, digits, . - _  (needed for catalogs)
// @name My Plugin
// @version 1.0
// @author You
// @description One sentence.
// @name.ru Мой плагин        the same text in another app language (name.xx, description.xx)
// @description.ru Одно предложение.
// @permissions messages.read notifications
// @domains api.example.com      only for network.client; *.example.com also works
// @categories text, tools       catalog only, up to three
```

Permissions: a plugin can only use what it lists, and the user sees the list before installing.

| Permission | Allows |
| --- | --- |
| `messages.read` | `message.*` events, `wg.messages.getList`, `wg.messages.currentChat` |
| `messages.send` | `wg.messages.send` |
| `messages.intercept` | `wg.intercept("message.beforeSend", …)` |
| `account.basic` | `wg.accounts.getMe`, `wg.tg.myId` |
| `ui.inject` | `wg.menu.addItem` and `wg.menu.removeItem` |
| `network.client` | `wg.net.fetch`, https only, only the domains in `@domains` |
| `notifications` | `wg.notifications.show` |
| `appearance` | `wg.appearance.*`: read and change the app font, the avatar shape and the flat interface. Used by the extra appearance plugin |

## The API

Everything hangs off the global `wg`. Calls that reach the app and answer later return a promise.

```js
// Events: message.received, message.sent, chat.didOpen, chat.didClose, app.foreground, app.background,
// and your own: wg.events.emit("x") reaches subscribers of "plugin.<id>.x".
wg.events.on("message.received", (m) => { /* m.peerId, m.id, m.text, m.date, m.authorId */ });
wg.events.once(pattern, f);  wg.events.off(pattern, id);  wg.events.emit(name, data);

// Change or cancel a message before it is sent. Return one of:
wg.intercept("message.beforeSend", (m) => {          // m.peerId, m.text
  return wg.HookResult.continue();                   // leave it
  return wg.HookResult.modify({ text: "new text" }); // change it, the next interceptor sees the new text
  return wg.HookResult.cancel("why");                // do not send
});

wg.kv.get(key); wg.kv.set(key, value); wg.kv.delete(key); wg.kv.keys(prefix); wg.kv.clear(prefix);   // JSON values

wg.menu.addItem({ id, title, hookName, locations: ["message"] });   // shows in the message menu
wg.on(hookName, (message) => { /* message.peerId, messageId, text, isOutgoing */ });

wg.messages.send(peerId, text, { silent: true });  wg.messages.getList(peerId, { limit: 50 });
wg.messages.currentChat();  wg.messages.openChat(peerId);
wg.accounts.getMe();  wg.tg.myId();

wg.ui.toast(text);  wg.ui.alert(title, text);  wg.ui.confirm(text);  wg.ui.prompt(title, { value, placeholder });
wg.notifications.show({ title, body, sound, delay });
wg.net.fetch(url, { method, headers, body, timeout });      // { status, headers, body }
wg.appearance.keys();  wg.appearance.get("font");  wg.appearance.set("squareAvatars", true);   // font, squareAvatars, avatarCorner (0-50), interface ("standard" or "classic")
wg.system.clipboardGet();  wg.system.clipboardSet(text);  wg.system.openURL(url);  wg.system.haptic("success");
console.log(…)   // appears in the plugin's log
```

## Good to know

* An interceptor has 0.6 seconds. If it does not answer in time the message goes out unchanged, and a plugin that keeps
  missing the deadline is left out until it is reloaded. Keep interceptors short and synchronous.
* A message whose text a plugin changed loses its formatting (bold, links with a title, …); only the plain text is kept.
  Plugins that change text only when they have to, as `link-cleaner.js` does, rarely get in the way of that.
* Secret chats are never passed to plugins.
* Errors are written to the plugin's log, and so is every call that failed (a missing permission, a network error).
* Modern syntax works (arrow functions, classes, `async`/`await`, template strings, `Promise`, `JSON`). Browser objects do
  not exist: no `URL`, `fetch`, `setTimeout` or `window`. Use `wg.net.fetch` for the network.

## Publish your own catalog

A catalog is a GitHub repository (or any https address) with `ayugram-plugins.json` at its root and the plugins next to it.
There is no account, no server and nothing to register: whoever adds your repository in the app gets your list.

```sh
python3 tools/make_catalog.py plugins/src \
    --base-url https://raw.githubusercontent.com/YOUR-NAME/ayugram-plugins/HEAD/src \
    --name "My plugins" --output plugins/ayugram-plugins.json
```

Push `plugins/` to a repository named like the address above, then add `github.com/YOUR-NAME/ayugram-plugins` in the
app. Run the command again whenever a plugin changes: the index carries the checksum the app verifies. The committed
`ayugram-plugins.json` still points at `YOUR-NAME`; it is a template.

To check plugins without a phone: `node --test Tests/AyuGram/plugins/plugins.test.mjs`. It runs them on the same
JavaScript the app uses, with a stand-in for the app that applies the same permission rules.
