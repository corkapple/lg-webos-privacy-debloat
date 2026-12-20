# LG webOS TV Privacy Debloat: disable ACR, telemetry and ads (root guide)

[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
![webOS 5.6](https://img.shields.io/badge/webOS-5.6.2-red)
![Shell](https://img.shields.io/badge/scripts-sh-green)

**How to stop an LG smart TV from tracking you.** A real, tested walkthrough for rooting an LG webOS TV with Homebrew Channel, turning off Live Plus (ACR) and telemetry, removing bundled apps, blocking 203 LG ad and tracking domains, and adding an optional OpenWrt router-level block. Includes the boot scripts and the mistakes that cost time.


> [!CAUTION]
> **This can brick your TV.** Rooting voids your warranty and can leave you stuck
> in a reboot loop or worse. Tested on one TV the author was willing to lose.
>
> **You'll need an AI assistant (Claude, Gemini, etc.) with shell access to the
> TV, not a copy-paste script.** Models/firmware differ, and several steps here
> only made sense after something broke and got diagnosed live. At every step,
> have the AI **check the real system state and say OK or NOT OK** — don't trust
> a command's own "success" message. Several below returned success while doing
> nothing.

## What this gets you

Confirmed by direct inspection, not just toggling a menu — on one webOS 5.6.2 TV:

- Root SSH that survives reboot, independent of LG's "Developer Mode" app
- Live Plus (ACR) off, plus `channelplus` and `watchedListCollection` off —
  these killed a rotating set of home-screen promo banners
- A 203-domain hosts-level block (ads/ACR/telemetry/recommendations), since the
  promo carousel turned out to have no single controlling setting
- Five bundled apps permanently gone, including some that silently got
  auto-restored by `applicationManager` itself
- LG's diagnostics uploader (`rdxd`) stopped, persistently
- LG's ACR binary (`/usr/sbin/acr2`) replaced by a do-nothing stub on every boot
- An optional router-level layer (OpenWrt) so the TV can't resolve LG domains or
  sidestep your DNS
- **Not included:** ads inside streaming apps (YouTube etc.), or LG's Ad
  Overlay system apps — both are outside what root access reaches here

## Portability

- **Likely to transfer:** the root exploit path (check
  [cani.rootmy.tv](https://cani.rootmy.tv) for your model/firmware first,
  always), Homebrew Channel's SSH + persistence mechanism, the Developer Mode
  wipe issue, the *technique* for finding reappearing apps and blocking ads.
- **Won't transfer as-is:** exact settings key names, the specific bundled app
  IDs, and filesystem paths on very different webOS versions. Find your own
  equivalents the same way this repo found these.

## The process

1. **Pair a remote-control connection** (port 3001, same protocol as official
   remote apps) — accept one pairing prompt on the TV. No root needed yet.
2. **Find your root exploit.** Check [cani.rootmy.tv](https://cani.rootmy.tv),
   then [webosbrew.org/rooting](https://www.webosbrew.org/rooting/). Here it was
   [slopbro](https://github.com/throwaway96/slopbro) — runs entirely over the
   connection from step 1, **no Developer Mode app needed.**
3. Homebrew Channel installs but shows "unelevated." Open it on the TV →
   Root Configuration → select **System Reboot** from inside that screen.
4. **The reboot-wipe problem:** if LG's Developer Mode app is installed, its
   `start-devmode.sh` wipes `/media/developer` (root, Homebrew) on *every*
   boot, by design. Fix: uninstall Developer Mode. You don't need it —
5. — because Homebrew Channel ships its **own SSH server** (`dropbear`,
   default `root`/`alpine`), started by Homebrew's own boot script,
   independent of Developer Mode entirely. This is what survives reboots.
6. **Settings only stick if written for real:** `luna-send -n 1 -i
   luna://com.webos.service.settings/setSystemSettings '{"category":"option",
   "settings":{"livePlus":"off"}}'` as root over SSH. The *remote-control*
   connection from step 1 often refuses to even show privacy-sensitive
   settings — check from the root shell instead.
7. **Removing bundled apps for real:** the polite API
   (`.../dev/remove`) reports success and does nothing for apps that came
   with the firmware. What works: delete the app's folders directly under
   `/media/cryptofs/apps/usr/palm/{applications,services,packages}/` and the
   matching `luna-service2/*.d/` entries across `/mnt/lg/{cmn_data,user}` and
   `/var`. Skip anything backed by a `squashfs` mount (`mount | grep squashfs`)
   — that's a core app (Netflix, YouTube here), not bloat.
8. **Persisting changes:** Homebrew's `startup.sh` runs
   `run-parts /var/lib/webosbrew/init.d/` every boot. Drop a script there —
   pure addition, fully reversible by deleting it.
9. **Check everything, every time** — see the warning above. This is the step
   that actually matters.

## Things that bit us

- **Apps that come back.** Some bundled apps get silently re-installed by
  `com.webos.applicationManager` itself on every boot — unrelated to root,
  Homebrew, or Developer Mode. Find yours: `grep NL_APP_INSTALLED
  /var/log/messages` after a reboot. Deleting after the fact isn't enough
  (timing: it restores ~60s in, our init.d scripts ran at ~35-45s, so a late
  delete still let it exist long enough to get promoted on the home screen).
  Fix: bind-mount an empty, read-only `tmpfs` over the app's path *before*
  that window, so it never has real content — see `scripts/75-remove-lg-apps`.
- **Never read-and-rewrite the same bind-mounted file in one command.**
  `/etc/hosts` is read-only here, so blocking domains means bind-mounting a
  custom file over it. Doing that by piping the *live* `/etc/hosts` into its
  own backing file truncates the source mid-read — we silently lost the
  `localhost` entries this way. Back the original up once, rebuild from that
  backup every time, never from the live file. See `scripts/80-block-lg-ads`.
- **`rdxd` is not ACR.** It's the remote-diagnostics uploader. The ACR binary is
  `acr2`. It has no service file of its own, so it's launched indirectly, and it
  only showed up briefly in `ps` after the TV woke from standby — a one-time audit
  right after boot missed it. Check `ps | grep -i acr` after a wake too.
- **Standby is not a reboot.** The boot scripts only run on a real restart. Check
  `uptime`, and restart over SSH (`reboot`) or by pulling power to test them.

## Router layer and honest limits

A hosts file only covers the domains listed. For a firmer block, do it on the
router too: `scripts/router-block-openwrt.sh` (NXDOMAIN for LG domains, force the
TV's DNS through the router, reject DNS-over-TLS, static lease).

This can't prove "nothing ever phones home". After a reboot, the TV still held
connections from the Netflix app and the web app engine to ordinary CDNs, none
from an LG ad/ACR process (traced socket-to-process). The only airtight option is
cutting the TV off from the internet, which defeats streaming. Also change the
default root password (`alpine`) once you're done.

## Files

- `scripts/70-stop-telemetry` — stops LG's `rdxd` diagnostics uploader, persistently
- `scripts/72-disable-acr2` — stubs out the ACR binary via bind mount, persistently
- `scripts/router-block-openwrt.sh` — router-side DNS/firewall layer (OpenWrt)
- `scripts/75-remove-lg-apps` — blocks reappearing bundled apps via early tmpfs mount
- `scripts/80-block-lg-ads` + `lg-ads-blocklist.txt` — 203-domain hosts block, sourced
  from [furkan-bayrak/lg-tv-blocklist](https://github.com/furkan-bayrak/lg-tv-blocklist)
  (firmware-update domains excluded so updates still work)
- `scripts/netmon.sh` — connection logger for TVs with no `tcpdump`, to verify
  nothing's phoning home with actual evidence

Each script's own header has the full install command and reasoning.

## FAQ

**How do I disable ACR (Automatic Content Recognition) on an LG TV?**
Turn off Live Plus in the menus, then, with root, set it off through `luna-send` and stub out the `acr2` binary with `scripts/72-disable-acr2`.

**How do I block LG ads and telemetry domains?**
Use `scripts/80-block-lg-ads` (hosts-level, 203 domains) and optionally `scripts/router-block-openwrt.sh` for a DNS-level block on an OpenWrt router.

**Can I remove LG bloatware apps permanently?**
Yes, but the polite API only pretends to. Step 7 and `scripts/75-remove-lg-apps` show what works, including apps that `applicationManager` reinstalls on boot.

**Will it work on my TV model or firmware?**
Maybe. Check [cani.rootmy.tv](https://cani.rootmy.tv) first. It was tested on one webOS 5.6.2 TV only.

**Can it brick my TV?**
Yes. Read the warning at the top.

## Credit

This documents a process; the actual tools are:
[slopbro](https://github.com/throwaway96/slopbro),
[webos-homebrew-channel](https://github.com/webosbrew/webos-homebrew-channel),
[cani.rootmy.tv](https://cani.rootmy.tv),
[lg-tv-blocklist](https://github.com/furkan-bayrak/lg-tv-blocklist). Also worth
knowing: [unspy](https://github.com/sojufx/unspy),
[cleanyourtv-WebOS](https://github.com/lasharor/cleanyourtv-WebOS),
[glasshouse](https://github.com/rorygallagher2024/glasshouse) — more complete
debloat/launcher-replacement toolkits, for a different model/TV each, so expect
the same adapting this repo needed.

## License

MIT for this write-up (see [LICENSE](LICENSE)). Doesn't cover the third-party
tools linked above — check their own licenses (mostly AGPL-3.0).
