# Shortcut Cue for Omarchy

Hold **Super** for a quarter second to see what you can press next. Add or
release **Shift**, **Ctrl** or **Alt** to filter the guide. Release Super to
dismiss it. Fast shortcuts skip the guide.

![Super shortcut guide in Catppuccin with example bindings](preview.png)

When a shortcut fires, a small toast shows its keys and action. Directional
shortcuts put the toast on the corresponding edge of the focused display.
The guide and toasts let clicks pass through and follow the current
Omarchy theme, font and motion settings.

![Super + F toast in Catppuccin Latte](screenshots/label.png)

## Install

Tested with Omarchy Edge 4.6, Hyprland 0.57.2 (Lua configuration) and
Quickshell 0.3.2 on ARM64. Requires the Omarchy shell, its plugin service
and Hyprland's Lua IPC. The settings widget uses the built-in bar.

**There are two parts to installation.** The shell draws the UI. A small
[Lua bridge](bridge.lua) wraps shortcut registration so the shell can learn
which action fired. Review both before enabling them. Plugins run with
your user permissions. No root access or input group membership is needed.

1. Install the plugin and back up the configuration.

   ```sh
   omarchy plugin add https://github.com/nicholasnadel/shortcut-cue.git --enable
   cp -p ~/.config/hypr/hyprland.lua ~/.config/hypr/hyprland.lua.bak-$(date +%Y%m%d-%H%M%S)
   ```

2. Edit `~/.config/hypr/hyprland.lua`. After the bootstrap, immediately **before**
   `require("default.hypr.omarchy")`, insert this line once.

   ```lua
   local cueOK, finishCue = pcall(dofile, os.getenv("HOME") .. "/.config/omarchy/plugins/io.github.nicholasnadel.shortcut-cue/bridge.lua")
   ```

3. Immediately **after** `require("hypr.bindings")`, insert this line to
   restore the original registration function. Save both changes together.

   ```lua
   if cueOK and type(finishCue) == "function" then finishCue() end
   ```

4. Verify before reloading. If verification fails, undo the two lines or
   restore your backup. After a successful reload, `configerrors` should be
   empty and `status` should report a positive binding count.

   ```sh
   hyprland --verify-config -c "$HOME/.config/hypr/hyprland.lua" && hyprctl reload
   hyprctl configerrors
   omarchy-shell shortcut-cue status
   ```

If you already have the bridge installed, keep just one copy of each line.
For updates, run `omarchy plugin update io.github.nicholasnadel.shortcut-cue`
and repeat the verification and reload step.

## Settings

Click the **keyboard icon** on the bar. Toggle the guide and action toasts
independently. Choose Short (450 ms), Normal (740 ms) or Long (1.4 s) for
the time a toast stays up before fading. Both features start enabled.
Preferences are saved in `~/.config/omarchy/shortcut-cue.json`.

![Shortcut Cue settings with the optional Ctrl + Backspace hint enabled](screenshots/settings.png)

**Hint for Ctrl + Backspace in apps** is off by default. Turn it on with
toasts enabled to see “Delete the previous word” outside the practice window.
This is the usual meaning in text fields. Apps can handle it differently.
A non-consuming binding observes only that combination and lets it through
to the app. It does not read text or check what was deleted. The binding
sends a shortcut event even when a password field has focus. Turn it off
if you prefer to keep editing shortcuts private.

**Try keys** opens a focused practice window for Backspace, Delete, arrows,
Home, End, Page Up and Page Down, including common Ctrl combinations. Press
**Esc** to close it. Try **Fn + an arrow** to see what the keyboard sends.
If it sends Home, the window shows Home. Hardware-only actions may send
nothing. These are common editing meanings, and individual apps can differ.
System shortcuts still run while practicing.

![Ctrl + Backspace in the practice window](screenshots/edit.png)

### Shell controls

Run `omarchy-shell shortcut-cue` followed by one of these commands.

| Command | Effect |
| --- | --- |
| `both` | Save guide and toasts enabled |
| `guideOnly` | Save guide on and toasts off |
| `labels` | Save toasts on and guide off |
| `pause` / `resume` | Temporarily suspend or resume feedback until the service reloads |
| `previewGuide` / `preview` | Preview the enabled guide or the Super + F toast, if bound |
| `tryKeys` | Open the practice window |
| `backWord true` / `backWord false` | Enable or disable the optional Ctrl + Backspace hint |
| `status` | Check the binding count, settings and current state |

## Scope and privacy

- The guide lists eligible, described Super bindings registered between the
  two Lua lines. It groups numbered families and assumes US key names for
  some numeric keycodes. Screenshots use a sample catalog.
- The bridge preserves the binding flags and forwards the original action.
  Hyprland reports wrapped dispatchers as Lua callbacks. A toast means the
  shortcut fired. The application may still fail to complete the action.
- Two non-consuming Super bindings start a delayed check of the four
  modifiers. Checks stop on release, action or timeout. The bridge sends
  action IDs and modifier masks over the local compositor event socket.
  The shell reads descriptions into memory when refreshing its catalog.
- No global typing listener, raw input access, key history or network requests.
  Only the focused practice window handles editing keys. It ignores ordinary
  letters and clears the displayed combination when closed.
- The overlay hides during shell lock and detected Omarchy Polkit prompts.
  Mouse, repeating, release, lock-enabled and some sensitive actions are
  excluded. Name filters can miss custom bindings or translations. Shortcut
  names can appear in screen shares.

## Remove

Run `omarchy-shell shortcut-cue pause`, then
`omarchy plugin disable io.github.nicholasnadel.shortcut-cue`. Remove both
Lua lines and repeat the configuration verification and reload above.
Disabling the shell plugin alone leaves the Lua callbacks registered.
Finally run `omarchy plugin remove io.github.nicholasnadel.shortcut-cue`.
You can delete `~/.config/omarchy/shortcut-cue.json` to forget your preferences.

## Development

From the repository root, run these checks with Lua, Node.js and Omarchy.

```sh
lua test.lua
node test.cjs
omarchy plugin validate "$PWD"
omarchy agent look plugin "$PWD"
```

[MIT license](LICENSE)
