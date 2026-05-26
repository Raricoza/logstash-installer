# logstash-installer

Interactive bash installer for Elastic Logstash on Linux.

## Modes

| Mode | Command | Notes |
|---|---|---|
| **Install + Configure** | `sudo ./install.sh --install` | Downloads Logstash, installs, configures output, validates |
| **Configure only** | `./install.sh --configure` | Configures an existing install, validates |
| **Interactive picker** | `sudo ./install.sh` | Prompts you to choose mode |

## Supported outputs

- **Elasticsearch** — self-managed or ECK (hosts, API key or user/pass, optional CA cert)
- **Elastic Cloud** — cloud_id + API key or `cloud_auth`
- **Elastic Serverless** — endpoint URL + API key

## Supported Linux distros

| Distro family | Install method |
|---|---|
| Debian / Ubuntu | `apt` via Elastic official repo |
| RHEL / Rocky / AlmaLinux / Fedora | `dnf` / `yum` via Elastic official repo |
| Other | tar.gz download to `/opt/logstash-<version>` |

## Quick start

```bash
# Clone or copy this directory to your Linux host
git clone <repo> && cd logstash-installer

# Mode 1: Fresh install
sudo ./install.sh --install

# Mode 2: You already have Logstash installed
./install.sh --configure
```

## What happens

### Install + Configure
1. Detects distro and architecture
2. Prompts for Logstash major version (8.x or 9.x)
3. Adds Elastic GPG key + repo and installs via package manager (or downloads tar.gz with SHA512 verification)
4. Prompts for output type and credentials (secrets are never echoed)
5. Renders a pipeline config to `/etc/logstash/conf.d/pipeline.conf` (or `<LS_HOME>/config/conf.d/` for tar installs)
6. Sets `chmod 600` on the pipeline file
7. Validates config with `logstash --config.test_and_exit`
8. Prints `systemctl` commands (package) or manual run command (tar)

### Configure only
Steps 4–8 above against an existing install. Install location is auto-detected or prompted.

## State file

The installer writes `~/.logstash-installer.env` after installation so that
`--configure` can find the Logstash binary on subsequent runs.

## Generated pipeline

The rendered pipeline uses a `heartbeat` input (30 s interval) and a `generator`
input (5 test events on startup) so you can verify events are flowing after you
start Logstash:

```
sudo systemctl enable --now logstash   # package install
# or
/usr/share/logstash/bin/logstash -f /etc/logstash/conf.d/pipeline.conf
```

## Verify with Docker (no Linux host needed)

```bash
# Debian/Ubuntu path
docker run --rm -it -v "$(pwd):/installer" ubuntu:22.04 bash -c \
  "apt-get update -q && apt-get install -y curl gpg && /installer/install.sh --install"

# RHEL/Rocky path
docker run --rm -it -v "$(pwd):/installer" rockylinux:9 bash -c \
  "dnf install -y curl && /installer/install.sh --install"

# tar.gz fallback (Alpine has no rpm/deb)
docker run --rm -it -v "$(pwd):/installer" alpine:3 bash -c \
  "apk add bash curl coreutils && bash /installer/install.sh --install"
```
