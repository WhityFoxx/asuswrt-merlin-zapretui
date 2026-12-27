# ZapretUI for Asuswrt-Merlin

Version 0.3.4 · experimental · independent project

Open [the interactive preview](dist/Preview.html) in a modern browser. It uses simulated router data and an illustrative sidebar. Changes reset on reload except named profiles stored in your browser. [Strategy editor screenshot](dist/Strategies.png)

ZapretUI adds **VPN → Zapret** inside the existing Merlin interface, alongside X-RAY when installed. The router uses its own menu, banner, scripts and authenticated session. The installer includes an ARM build of Zapret 2. It works offline and never installs firmware, a separate web server or a VPN. It does not change SSH keys, Xray configuration or swap files. Restrict SSH and administration to your trusted LAN.

## Quick install on an RT-AX58U

Read the prerequisites below and back up your JFFS scripts first. Paste this line into the **router SSH shell**. A new copy installs stopped.

```sh
curl -fsSL https://raw.githubusercontent.com/WhityFoxx/asuswrt-merlin-zapretui/v0.3.4/install.sh | sh
```

The public installer verifies the release archive with SHA-256 before extraction and cleans up its temporary directory. To check the download only, replace `| sh` with `| sh -s -- --check`. This option does not test the firewall. The installer, GUI and bundled service work without `mktemp`.

### Windows alternative

With Git for Windows and OpenSSH installed, paste this line into **Windows PowerShell**. When prompted, enter your router's SSH login and address, for example `admin@192.168.50.1`. Verify the SSH fingerprint. A new copy installs stopped. Read the prerequisites below before running the command.

```powershell
$d=Join-Path $env:TEMP ([guid]::NewGuid()); git clone -q --depth 1 -b v0.3.4 https://github.com/WhityFoxx/asuswrt-merlin-zapretui.git $d; if (!$LASTEXITCODE) { & "$d\Install-ZapretUI.ps1" -Router (Read-Host 'Router login, e.g. admin@192.168.50.1') }
```

The script uploads the verified package to the router over SCP. For a nonstandard SSH port, add `-Port 2222` just before the closing brace, substituting your port.

### Prerequisites and manual ZIP option

1. Confirm Merlin is in router mode, Entware is mounted at `/opt` on your USB drive, and both LAN SSH and JFFS custom scripts are enabled in Administration → System. You need a spare Merlin page slot, compatible iptables and kernel NFQUEUE support. Back up your router settings and JFFS scripts. ZapretUI registers tagged entries in `services-start` and `service-event-end`.
2. Extract the entire project ZIP. In PowerShell, from the extracted ZapretUI folder, run the line below. Substitute your router login and address. You may append `-Port 2222` for a nonstandard SSH port. Verify the router fingerprint on first connection. Windows OpenSSH must be available. The script uploads by SCP and then installs by SSH, so it may ask for your password twice. Use `-WhatIf` to verify the local archive without connecting.

```powershell
.\Install-ZapretUI.ps1 -Router admin@192.168.50.1
```

3. Hard-refresh Merlin. Go to **VPN → Zapret → Domains → Included** and add a domain you want to test. Under **Overview** click **Start**. The private engine initially stays stopped, including after a reboot. There is no separate engine installation. Newly installed copies start with an empty list, IPv4 only, HTTP and HTTPS on TCP 80/443 and QUIC on UDP 443. Other installations retain their existing settings.
4. Check the detected interface and queue under Activity and watch the Overview resource readings. Try one domain using a client outside Xray routing. Zapret cannot inspect the original destination inside an encrypted Xray tunnel. Avoid overlapping routing rules. A successful start does not prove that the two tools will work together on every router or ISP.

The installer identifies ARMv7 or ARM64, selects a binary from the pinned [nfqws2-keenetic 1.6.5 release](https://github.com/nfqws/nfqws2-keenetic/releases/tag/v1.6.5) and validates checksums before its version check. It uses a private runtime with separate firewall chain names. The bootstrap does not run the upstream package's post-install scripts. It does not change the global TCP liberal or checksum settings. On start, the engine can load existing kernel modules, enable connection tracking accounting and install NFQUEUE rules. It uses queue 300. If the firewall is reset while running, use Restart to reapply its rules. Verify that your WAN interface has not changed.

## Space and memory

- The combined upload is about 0.7 MiB. Allow several MiB in temporary RAM storage for upload and unpacking. The PowerShell installer removes its staging files when the remote script exits. An interrupted upload may remain in `/tmp` until reboot.
- The GUI source occupies about 93 KiB on JFFS. The private engine occupies roughly 0.5 MiB with 4 KiB file blocks, before directories, lists and logs. Installation requires 512 KiB free on JFFS and 10 MiB free on `/opt`. These are conservative space checks. A 64 GB USB drive is ample if it has this space free. Keep an eye on lists and logs in automatic mode.
- The browser renders the dashboard. No extra web daemon runs continuously. The process readings show resident memory in KiB or MiB. Shared pages can be counted in both totals. Linux network queues and connection tracking consume additional kernel memory. There is no reliable fixed RAM cost. A [community test](https://github.com/bol-van/zapret2/discussions/51) reported 2.6 MB for a minimal nfqws2 run before cache growth. For planning, leave 32–64 MiB of available physical RAM as headroom with Xray already running. This is a recommendation, not a measured peak or hard limit.
- Test under your normal load. Compare available RAM and swap use before and after Start. A 2 GB swap file does not add 2 GB of physical RAM. Sustained swapping to USB can slow routing. The offline preview contains simulated values. The hardware measurements are also available by running `/jffs/addons/zapretui/zapretui.sh resources` over SSH.

## Existing installations and updates

The installer keeps existing settings, lists and binaries. It upgrades the unmodified managed service from v0.3.0 through v0.3.3 to support the new profiles. It also updates the stock v0.3.0 launcher. A custom launcher or external S51 installation stays unchanged. New installs omit the extra automatic hostname debug log. The installer saves an older GUI directory under `/jffs/addons/.zapretui-old.*/previous`. It refuses to overwrite a classic, conflicting or incomplete engine installation. The existing GUI support for classic Zapret remains available for manual installations. The managed package is separate from opkg. Do not install a second copy of nfqws2 on top of it.

| Engine | Service script | Settings and lists |
| --- | --- | --- |
| Bundled private runtime | `/opt/share/zapretui/launcher.sh` | `/opt/share/zapretui/nfqws2.conf` and `lists/` |
| [nfqws2-keenetic](https://github.com/nfqws/nfqws2-keenetic) on Entware | `/opt/etc/init.d/S51nfqws2` | `/opt/etc/nfqws2/nfqws2.conf` and `lists/user.list`, `lists/exclude.list` |
| [Classic Zapret](https://github.com/bol-van/zapret) | `/opt/zapret/init.d/sysv/zapret` | `/opt/zapret/config` and `ipset/zapret-hosts-user.txt`, `ipset/zapret-hosts-user-exclude.txt` |

Use one engine. The Entware layout takes priority when both exist. Classic needs `NFQWS_ENABLE=1` and an existing strategy using hostlist placeholders. The dashboard reads queue 300 for Zapret 2 or 200 for classic unless overridden by a numeric queue setting. Multiple simultaneous instances, custom init paths and packet strategies without hostlist support have not been tested.

The RT-AX58U V1 uses mainline Merlin. V2 uses GNUton's build. Check the [supported hardware](https://github.com/Asuswrt-Merlin/asuswrt-merlin.ng/wiki/Supported-Devices) before considering any firmware change. No physical router test has been performed.

## Manual SSH alternative

If PowerShell scripts are restricted, copy `dist/zapretui-0.3.4.tar.gz` and its matching `dist/SHA256SUMS` to an empty temporary directory on the router. Compare the digest to the trusted local copy, then run these commands from that directory.

```sh
sha256sum -c SHA256SUMS && tar -xzf zapretui-0.3.4.tar.gz && sh zapretui/install.sh
```

## Packet strategies

Open **VPN → Zapret → Strategies**. Choose a preset, change the controls, or paste a complete supported configuration into **Generated configuration**. Use the displayed format for your engine. For Zapret 2, paste the full double-quoted `NFQWS_ARGS` and optional `NFQWS_ARGS_QUIC` assignments. Valid pasted text updates the controls. Unsupported options disable saving and applying. Only the validated settings are sent to the router. **Save as** stores the strategy in this browser. **Apply strategy** updates the router. A running engine restarts. A stopped one uses the new configuration on next start.

| Preset | HTTP | HTTPS | QUIC |
| --- | --- | --- | --- |
| Split | Split at byte 1 | Split at byte 1 | Default handling |
| Mixed | Split at byte 2 | Reorder at byte 1 and the middle of the second-level domain | Default handling |
| Fake + split | Split at byte 1 | Three fake packets followed by splitting | Six fake packets |

These are starting points. Test with your own connection. No preset is applied automatically. The editor accepts byte positions 1–64, TLS fake repeats 0–12 and QUIC repeats 0–16. It validates fields again on the router. Arbitrary shell options and Lua scripts are excluded. **Save as** keeps up to 40 named profiles per browser origin and engine. Only **Apply strategy** changes the router.

The editor appends an override after your original settings. Classic profiles replace the effective `NFQWS_OPT` value. Zapret 2 profiles override `NFQWS_ARGS`. They cover HTTP and TLS on TCP 80/443. Other services from the original profile, such as MTProto, may lose their processing. With zero QUIC repeats, Zapret 2 keeps its original `NFQWS_ARGS_QUIC` and classic leaves UDP out of the override. Positive repeats replace the UDP 443 profile for QUIC. These basic profiles leave firewall queue ports unchanged. Zapret 2 requires its usual anti-DPI Lua library and the relevant configured blobs for fake packets.

**Reset draft** discards unsaved edits. **Restore original** removes only the managed strategy block and retains mode and list changes. Restore before uninstalling if you want your previous strategies back. If the managed block has been modified externally, the editor refuses to overwrite it. Review the configuration over SSH.

### Flowseal ALT profiles

In **Strategies → Flowseal ALT**, choose one of the 14 general ALTs, four Fake TLS Auto ALTs or two Simple Fake ALTs. The arrows cycle through drafts. **View profile rules** shows each protocol's actions. **Save as** keeps the selection in your browser. Use **Apply strategy** to activate it, and **Restore original** to remove all overrides. Selecting a basic preset or a saved custom strategy replaces an ALT. [Preview the selector](dist/Flowseal.png).

- Requires the bundled Zapret 2 service with its stock mode definitions, blobs and Lua files. The selector is hidden for classic, external and unsupported custom services. The router accepts only the 20 known identifiers, each with a separate opt-in Discord variant.
- By default the web and QUIC rules use the existing TCP 80/443 and UDP 443 setup. Your Included and Excluded lists remain in control. Add the domains you want to test first. YouTube-specific handling uses the intersection of the upstream YouTube group and your selected hosts. ALT9 and ALT13 have a separate Googlevideo rule. ALT5 uses a shared web rule. Newly auto-learned hosts can use the general rule until the next service restart.
- **Include Discord voice and media ports** queues additional TCP ports 2053, 2083, 2087, 2096 and 8443, plus UDP 19294–19344 and 50000–50100. Discord discovery and STUN can match other apps on these UDP ports regardless of the domain lists. Media rules require `discord.media` in hostlist mode. Leave this option off if you only need web traffic. Enabling it does not open inbound ports.
- These router adaptations exclude Windows capture, optional WebSocket handling, GameFilter, upstream IP lists and blanket IP fallback profiles. They do not download or replace your domain lists. Xray-tunneled connections may not expose the original hostname. Check one directly routed client at a time.
- The [Flowseal source snapshot](https://github.com/Flowseal/zapret-discord-youtube/tree/88eb5d4a216c6d68ca3acd23a331038b52d3b889) supplies the actions and YouTube grouping in [vendor/flowseal.json](vendor/flowseal.json). Packet templates were mapped by identical bytes to the bundled blobs. See [license and credits](vendor/LICENSE-Flowseal.txt). Builds are offline and include no Windows executables. The extra profiles are compiled into the managed service at build time.

## Operation

- **Overview** shows process state and samples the NFQUEUE packet sequence while visible. Packet rate is an estimate based on counter changes. A running process does not guarantee that traffic is queued or that a strategy works with your ISP. A missing counter can indicate a missing kernel module, a different queue number or inactive rules. Start, stop and restart are runtime controls. Boot policy stays with the existing engine.
- **Filtering mode** switches the stock `NFQWS_EXTRA_ARGS` preset or classic `MODE_FILTER`. The presets govern domain selection. They do not rewrite custom packet strategies, port filters or firewall policies. Unsupported mode values are read-only.
- **Domains** accepts one domain per line by paste or **Import .txt** (UTF-8, up to 1 MiB). Review the count and choose **Add domains** to append up to 256 new names per batch. Duplicate names are skipped. Fix invalid entries and conflicts with the opposite list, or choose **Keep only new domains**. Each new name must use ASCII and fit within 63 characters. Blank lines and lines beginning with a hash are ignored. A batch transfers in small parts and commits together, restarting a running service once. Wait for confirmation before leaving the page. **Export list .txt** downloads all saved plain names in the first 5,000 lines of the selected list, including names outside the current search or page. Comments and custom rules stay on the router. Avoid simultaneous edits from other tabs or SSH.
- **Activity** shows configured ports, WAN interface when defined and the last 12 requests made through the panel. This is not a browsing log. The state snapshot includes domain names and is stored in Merlin's user web directory. The latest service command output stays in `/tmp/zapretui/service.log`.
- **Recovery** edits keep the prior file alongside the original with a `.zui-backup` suffix. A failed service restart triggers an attempt to restore the previous file and restart again. This only checks the process. If connectivity deteriorates despite a successful restart, stop the service and restore your known-good configuration.
- **Troubleshooting** run `/jffs/addons/zapretui/zapretui.sh check`. Refresh the admin login if requests time out. Check that the hook is present in `/jffs/scripts/service-event-end`. Reboot to clear stale temporary state. Do not retry unconfirmed edits until you verify the actual lists.

## Unregister

```sh
/jffs/addons/zapretui/zapretui.sh uninstall
```

This stops a running bundled engine and removes the page, its tagged menu entry and hooks. It leaves the add-on source, engine, configuration and backups in place. Hard-refresh Merlin. If you want to reinstall the same version, run the installed script with `install`.

## Build and tests

Run `python build.py` from the project directory with Python 3.9+. The offline archive contains both ARM binaries, runtime data, the ASP and installer with SHA-256 checksums. The build pulls selected files only from the pinned local Entware IPK in vendor. Its source feed is https://nfqws.github.io/nfqws2-keenetic/all/ and its hash is recorded in engine.py. The engine is a third-party build of [Zapret 2](https://github.com/bol-van/zapret2). The build adapts its launch script and starter configuration. Run `python tests/installer.py` for simulated install and checksum tests with dummy executables. Inspect the sources under `src/`. The demo transport is excluded from the ASP.

- On Linux, run `bash tests/arm.sh /path/to/tools` with static `busybox`, `qemu-arm-static` and `qemu-aarch64-static` in the tools directory. Run as an ordinary user with unprivileged user namespaces enabled. The test uses an isolated root and network namespace, simulated Merlin hooks and firewall commands, and both packaged binaries in configuration-only mode. It omits the daemon's privilege switch. It cannot verify hardware, kernel modules, routing, throughput or RAM use.
- `python tests/backend.py` uses temporary service fixtures with a POSIX shell and OpenSSL. On Windows it expects Git Bash. It does not access a router.
- `node tests/ui.cjs` and `node tests/merlin.cjs` use Playwright and Chromium. Provide Playwright through local Node resolution or the PLAYWRIGHT_MODULE environment variable. The second test exercises the packaged ASP with simulated Merlin requests.

The design follows the [Merlin add-on API](https://github.com/Asuswrt-Merlin/asuswrt-merlin.ng/wiki/Addons-API) and takes inspiration from [XrayUI](https://github.com/DanielLavrushin/asuswrt-merlin-xrayui). There is no dependency on XrayUI or the Jarvis322 GUI.
