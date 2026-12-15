## New machine setup (data not tracked in git)

These files / dirs contain local state that should be copied from a previous
machine or recreated manually. They should **NOT** be managed by stow / git.

### Shells

- fish history: `~/.local/share/fish/fish_history`
- zoxide db: `~/.local/share/zoxide/db.zo`

### SSH and GPG keys

Copy SSH and GPG state from the old machine:

    tar -czf ~/ssh-gpg.tgz -C ~ .ssh .gnupg

Restore it on the new machine:

    tar -xzf ~/ssh-gpg.tgz -C ~
    chmod 700 ~/.ssh ~/.gnupg
    find ~/.ssh -type f -name '*.pub' -exec chmod 644 {} +
    find ~/.ssh -type f ! -name '*.pub' -exec chmod 600 {} +
    find ~/.gnupg -type d -exec chmod 700 {} +
    find ~/.gnupg -type f -exec chmod 600 {} +
    gpgconf --kill all

Check that SSH and GPG can see the restored keys:

    ssh-add -l
    gpg --list-secret-keys --keyid-format=long

If GPG keys are hardware-backed, copy `~/.gnupg` for config, trust, and key
stubs, then pair the same hardware key on the new machine.

### NetworkManager profiles

NetworkManager profiles are stored as keyfiles in
`/etc/NetworkManager/system-connections/*.nmconnection`. Copy them from the old
machine:

    sudo tar -C /etc/NetworkManager -czf ~/nm-connections.tgz system-connections

Restore them on the new machine:

    sudo tar -C /etc/NetworkManager -xzf ~/nm-connections.tgz
    sudo chown root:root /etc/NetworkManager/system-connections/*.nmconnection
    sudo chmod 600 /etc/NetworkManager/system-connections/*.nmconnection
    sudo restorecon -Rv /etc/NetworkManager/system-connections
    sudo nmcli connection reload

### System config

`system/etc/` mirrors files that belong in `/etc`. Copy them into place rather
than stowing.

NetworkManager defaults for Wi-Fi and wired networks (no hostname sent over
DHCP, a random MAC address per wired network):

    sudo install -D -m 644 system/etc/NetworkManager/conf.d/50-privacy.conf /etc/NetworkManager/conf.d/50-privacy.conf
    sudo systemctl reload NetworkManager

Udev rule for the Mustang amp:

    sudo install -D -m 644 system/etc/udev/rules.d/50-mustang-uaccess.rules /etc/udev/rules.d/50-mustang-uaccess.rules
    sudo udevadm control --reload
    sudo udevadm trigger

### KDE Wallet

KDE Wallet data lives in `~/.local/share/kwalletd`. Copy the wallet data and
config from the old machine:

    tar -czf ~/kwallet.tgz -C ~ \
      .local/share/kwalletd \
      .config/kwalletrc \
      .config/kwalletmanagerrc

Restore them on the new machine:

    tar -xzf ~/kwallet.tgz -C ~
    chmod 700 ~/.local/share/kwalletd
    chmod 600 ~/.local/share/kwalletd/* ~/.config/kwalletrc ~/.config/kwalletmanagerrc

### Thunderbird

Thunderbird keeps everything in `~/.config/thunderbird`: the profile in
`default-profile/`, with accounts, saved passwords, add-ons and their settings,
preferences, filters and the local mail cache.

To move everything, close Thunderbird and copy the whole folder from the old
machine (official supported way to export / import). The archive holds passwords
and mail, so keep it private:

    tar -czf ~/thunderbird.tgz -C ~/.config thunderbird

Restore it on the new machine before starting Thunderbird:

    tar -xzf ~/thunderbird.tgz -C ~/.config

Dotfiles here are only a second inspectable copy of adjusted settings, not
needed on a new machine if restoring through the above route.

`thunderbird-addons/` holds sources of local add-ons; `edit-following` adds
"this and all following occurrences" when editing or deleting an occurrence of a
recurring event in a calendar (official thunderbird still has this feature
marked as "not implemented", though it may arrive at some point).

### Colorschemes

In order to make applications more uniform in their UI and colorschemes, there's
a generic palette (see `palette/README.md`) which some applications use.

#### Thunderbird

Thunderbird uses the palette through `chrome/palette.css` in its profile, which
`chrome/userChrome.css` imports. Both files come with the `thunderbird` Stow
package, so there is nothing to set up by hand. See the Thunderbird section
above for moving the rest of the profile.

#### Obsidian

Obsidian's light mode uses this desktop palette through the AnuPpuccin theme and
one CSS snippet, `obsidian/snippets/primary-light.css`. The vault's settings
live inside the vault (`.obsidian/`), so this isn't stowed. On a new install:

1. Install the AnuPpuccin theme and the Style Settings plugin from Obsidian's
   community lists.
2. Link the snippet into the vault, then turn it on in Settings -> Appearance ->
   CSS snippets:

       ln -s obsidian/snippets/primary-light.css "<vault>/.obsidian/snippets/"

3. In Style Settings -> AnuPpuccin -> Rainbow Folders, set Rainbow style to
   "Full".
4. Set the interface and text fonts to Inter (Settings -> Appearance -> Font).
   Leave AnuPpuccin's two editor fonts empty (Style Settings -> AnuPpuccin ->
   Typography), so the editor follows the text font.

The snippet sets every light-mode color itself; leave AnuPpuccin's Color
Overrides in Style Settings empty, or they compete with it.

### Fonts

The `fonts` Stow package only carries the custom icon font and the fontconfig
setup. Install everything else from where it is packaged (e.g. on Fedora):

    sudo dnf install rsms-inter-vf-fonts adwaita-sans-fonts \
      cascadia-fonts-all fira-code-fonts jetbrains-mono-fonts-all \
      adobe-source-code-pro-fonts source-foundry-hack-fonts powerline-fonts \
      google-noto-fonts-all google-roboto-fonts google-roboto-condensed-fonts

Inter is the KDE system font (close to Apple's San Francisco font; set it in
System Settings); Adwaita Sans is the Thunderbird UI font; the monospace fonts
are the WezTerm fallback chain for code.

The generic "Monospace" font name resolves to the code font picked in
`fonts/.config/fontconfig/conf.d/10-web-fonts.conf`, so switching code fonts
means changing that file and `wezterm.lua`, nothing else.

Leave anti-aliasing and hinting in System Settings -> Fonts alone: applying them
writes a rule into `~/.config/fontconfig/fonts.conf` that re-enables hinting for
icon fonts and makes them look bolder (see `conf.d/20-icon-fonts.conf`).

Other fonts without a package go in `/usr/local/share/fonts/<first letter>/`.
Some of them may not be redistributable, so they stay out of this repo. Download
them manually or copy from the previous machine:

- Nerd Fonts from https://github.com/ryanoasis/nerd-fonts/releases:
  `NerdFontsSymbolsOnly`, `JetBrainsMono`, `FiraCode`, `Hack`, `AnonymousPro`,
  `ProFont`
- Klee One and Zen Maru Gothic from https://fonts.google.com
- SF Mono from https://developer.apple.com/fonts (Apple license, no
  redistribution)
- Meiryo and Klingon pIqaD HaSta: copy from the previous machine

Then rebuild the font cache:

    fc-cache -f

### Anki

Install the official Linux ARM64 bundle from https://apps.ankiweb.net/ under
`~/packages/anki-<version>/anki-linux`. Do not use the old Python virtual
environment.

Anki data, including profiles, media, add-ons, and preferences, lives in
`~/.local/share/Anki2`. Copy it from the previous machine or restore it from a
backup.

After installing a new Anki version, update the `Exec`, `TryExec`, and `Icon`
paths in `desktop/.local/share/applications/anki.desktop` to point at the new
bundle.

### Local LLMs

Keep downloaded models in `~/packages/llms` as a Btrfs subvolume to exclude them
from home snapshots. The `llms` Stow package links only
`llama-server-models.ini` into that directory; the installer disables directory
folding for this package. Edit the linked preset beside the models to update the
tracked copy in dotfiles. `lmgo` reads `$PACKAGES/llms/llama-server-models.ini`.

On a new machine, create the model subvolume before stowing the preset:

    mkdir -p ~/packages
    btrfs subvolume create ~/packages/llms
    STOW_FOLDERS=llms sh install

### npm

Set the global prefix so packages install under the user's home:

    npm config set prefix ~/.npm-global

### AI code agents + ACP servers

Agents:
- claude code: follow the
  [instructions](https://code.claude.com/docs/en/setup)
- codex: follow the [instructions](developers.openai.com/codex/cli), basically
  just `npm install -g @openai/codex`
- gemini: follow the
  [instructions](https://github.com/google-antigravity/antigravity-cli), but
  stop the install script before its last step (`agy install`), which edits the
  shell profile. Then, run `agy` and log in, and turn off telemetry in `/config`
  (no equivalent `settings.json` option).

ACP servers:
- claude-agent-acp: `npm install -g @agentclientprotocol/claude-agent-acp`
- codex-acp: `npm install -g @agentclientprotocol/codex-acp`
