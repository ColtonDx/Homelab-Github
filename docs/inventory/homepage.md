# Homepage

What you can set in the inventory to change what Homepage shows. Everything else (layout, names, icons) is in `docker/homepage/config/`.

Icons are served by the `homepage-icons` stack at `https://homepage-icons.<docker_subdomain>.<domain>/icons/`, so deploy that stack before pushing the config. Icon lines name a file there (e.g. `{{ icons_url }}/proxmox.png`); to add one, add it to the homepage-icons image first.

## Under `all: vars:`

| Variable | What it changes |
|---|---|
| `domain` | The domain in every app link |
| `docker_subdomain` | Docker app links: `https://<app>.<docker_subdomain>.<domain>` |
| `homepage.title` | The page title |
| `homepage.kubernetes_subdomain` | Kubernetes app links (Rancher, Longhorn): `https://<app>.<subdomain>.<domain>` |
| `homepage.weather` | The weather widget: `label`, `latitude`, `longitude`, `timezone` |

## On a host

| Variable | What it changes |
|---|---|
| `homepage_url` | Where that host's tile links to, and what its status dot checks |

These hosts need it: `gitlab`, `hashicorp-vault`, `kasm`, `PVE-VM-1`, `PVE-VM-2`, `PVE-VM-3`, `truenas-scale`, `truenas-claw`, `unraid`, `citadel`, `core-switch-1`, `plex`, `apc-pdu`, `eaton-ups`, `home-assistant`, `kvm`, `slzb06`, `agents-vm`, `monitoring`.

## Example

```yaml
all:
  vars:
    domain: example.com
    docker_subdomain: apps
    homepage:
      title: My Homepage
      weather: { label: Home, latitude: 0.0, longitude: 0.0, timezone: UTC }

plex:
  homepage_url: "https://192.0.2.12:32400"
```
