# Hide My Email for Omarchy

Make iCloud **Hide My Email** addresses from the Omarchy bar.

![The Hide My Email panel](preview.png)

- **Left click** (or `omarchy-shell shell toggle daankrol.hidemyemail`): a panel. Type what the address is for and press **Enter**: a new address is made with that label and copied to the clipboard. The same text searches your existing addresses; **Up/Down + Enter** or a click copies one of those.
- **Right click**: make a new address labelled "Omarchy" straight away and copy it.
- `omarchy-shell daankrol.hidemyemail create "label"`: the same from a keybinding or script.


## Signing in

The bar icon is red until you have signed in. Click it and choose *Sign in to iCloud*, or run:

```
bin/hme login
```

It asks for your Apple ID, password and a 2FA code once. The session cookies are kept in `~/.local/state/omarchy-hide-my-email/`, the password in your keyring (so the session can be renewed without asking again). `bin/hme logout` removes both.

This uses the same private iCloud web API as icloud.com (through [pyicloud](https://github.com/timlaing/pyicloud)); Apple can change it at any time. Apple limits how many addresses you can make per hour.

## CLI

```
hme status | login | logout
hme new [LABEL] [--note NOTE] [--copy]
hme list [--all]
hme deactivate ID | reactivate ID | delete ID
```

All commands print JSON. Every command except `login` gives up after 45 seconds (`HME_DEADLINE`) and then prints `{"state": "error", "timeout": true, ...}` with exit status 4. The panel adds its own 90-second watchdog on top, and after a create that timed out it fetches the list again before it allows another create, so you can see whether iCloud made the address anyway.

## Install

```
omarchy plugin add https://github.com/Daankrol/omarchy-hide-my-email.git --enable
```

Then click the icon in the bar and sign in.

Dependencies: an iCloud+ subscription, [`uv`](https://docs.astral.sh/uv/) (installs `pyicloud` for the script on first run), `wl-copy` (wl-clipboard) and `secret-tool` (libsecret) with a running keyring such as gnome-keyring. All but iCloud+ ship with Omarchy.

## Remove

```
~/.config/omarchy/plugins/daankrol.hidemyemail/bin/hme logout   # forget session and password
omarchy plugin remove daankrol.hidemyemail
```

## Development

```
git clone https://github.com/Daankrol/omarchy-hide-my-email.git
ln -s "$PWD/omarchy-hide-my-email" ~/.config/omarchy/plugins/daankrol.hidemyemail
omarchy bar put daankrol.hidemyemail --section right
node omarchy-hide-my-email/tests/model.test.js
```

## License

MIT
