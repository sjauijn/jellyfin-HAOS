<p align="center">
  <img src="https://raw.githubusercontent.com/sjauijn/jellyfin-HAOS/refs/heads/main/icon.png" alt="icon">
</p>

# Jellyfin — Home Assistant app

I maintain this app, along my other apps and custom integrations for the Home Assistant, solely for my own use. As long as I'm actively using them myself, I'll continue developing and updating them; otherwise, support for apps and(or) custom integrations I no longer need will be discontinued.

## Quick Start

Webui can be found at `http://<your-ip>:8096`, `https://<your-host>:8920` (when `ssl` is on) or through the sidebar using Ingress.

### Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `ssl` | bool | `false` | Serve HTTPS on port 8920. |
| `certfile` | str | `fullchain.pem` | Certificate file in `/ssl`. |
| `keyfile` | str | `privkey.pem` | Private key file in `/ssl`. |
| `TZ` | str | `Europe/Paris` | Timezone. |
| `data_location` | str | `/data/jellyfin` | Where Jellyfin data is stored, e.g. `/share/jellyfin`. The default is the private storage of the app. Changing this option does not move existing data. |
| `log_level` | list | `info` | `debug`, `info`, `warning` or `error`. |
| `DOCKER_MODS` | list | | One additional Docker mod. |

### Example configuration

```yaml
ssl: true
certfile: fullchain.pem
keyfile: privkey.pem
TZ: "Europe/Paris"
data_location: "/share/jellyfin"
DOCKER_MODS: "linuxserver/mods:jellyfin-amd"
```

### Docker mods

Only one mod can be selected:

- `linuxserver/mods:jellyfin-opencl-intel`: Intel OpenCL (HDR tone mapping)
- `linuxserver/mods:jellyfin-amd`: AMD hardware acceleration
- `linuxserver/mods:jellyfin-rffmpeg`: run FFmpeg on a remote machine

### HTTPS

1. Put the certificate and the key into the Home Assistant `/ssl` folder.
2. Set `ssl: true` and restart the app.
3. Open `https://<your-host>:8920`. The host name or IP must be listed in the certificate.