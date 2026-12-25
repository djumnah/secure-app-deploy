# secure-app-deploy

[![CI](https://github.com/djumnah/secure-app-deploy/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/djumnah/secure-app-deploy/actions/workflows/ci.yml)

Ansible project that turns a fresh AlmaLinux 9 server into a hardened Docker host with automatic deploys, rollback, tested backups and alerts.

It's built for small teams that run an app on a single server and want to know what's on it, ship updates without breaking the site, and be sure their backups work. [Miniflux](https://miniflux.app), an open-source feed reader, is the example app.

## Architecture

```mermaid
flowchart LR
    dev([Developer]) -->|git push| repo
    user([User]) -->|HTTPS| caddy

    subgraph github [GitHub]
        repo[main branch] --> ci[CI checks]
    end

    subgraph server [AlmaLinux 9 server]
        deploy[Deploy timer]
        subgraph compose [Docker Compose]
            caddy[Caddy] --> app[Miniflux] --> db[(PostgreSQL)]
        end
        monitor[Health check]
        backup[(Daily backups)]
        deploy --> compose
        monitor --> caddy
        db --> backup
    end

    deploy -.->|pull if CI passed| github
    monitor -.->|down / recovered| phone([Phone])
```

## Features

- **Hardened server:** SSH keys only, no root login, firewall, fail2ban, audit logging and nightly security updates. SELinux is enforcing, for containers too.
- **Isolated app:** only Caddy is exposed. PostgreSQL sits on an internal network with no internet access.
- **CI on every push:** Ansible and YAML linting, a secret scan of the full Git history, and an image scan that fails on critical vulnerabilities with a fix.
- **Pull-based deploys:** the server deploys new commits on `main` once CI has passed. GitHub never gets access to the server.
- **Automatic rollback:** if the health check fails after a deploy, the previous version is started again.
- **Backups:** a verified database dump every day, kept for 7 days, and a restore script that keeps the live data until the new copy is loaded.
- **Alerts:** one message when the app goes down and one when it recovers.

## Tested

| Scenario | Result |
|---|---|
| [Lynis](https://cisofy.com/lynis/) audit, before and after hardening | [68](reports/lynis-before.txt) → [80](reports/lynis-after.txt) |
| Commit that fails CI | [Not deployed](https://github.com/djumnah/secure-app-deploy/commit/ec3ba16) |
| Commit that passes CI but breaks the site | [Rolled back](https://github.com/djumnah/secure-app-deploy/commit/b1c31a0) after 30 seconds of errors |
| All data deleted, then restored from backup | 112 of 112 articles, same checksum, 9 seconds |
| New server built from this repository | 5 minutes, then the backup was restored on it |

Measured on a KVM virtual machine with 2 vCPUs and 4 GB of RAM.

## Getting started

### Requirements

- Linux with KVM, libvirt and `virt-install`, or another AlmaLinux 9 server with SSH key access and passwordless sudo
- [uv](https://docs.astral.sh/uv/)

### 1. Create a server

```bash
git clone https://github.com/djumnah/secure-app-deploy.git
cd secure-app-deploy
ssh-keygen -t ed25519 -f ~/.ssh/secure-app-deploy
lab/create-vm.sh app-lab 192.168.122.60 ~/.ssh/secure-app-deploy.pub
```

### 2. Configure

```bash
uv venv --python 3.13 .venv && source .venv/bin/activate
uv pip install -r requirements.txt
cd ansible
ansible-galaxy collection install -r requirements.yml

sed 's/192.0.2.10/192.168.122.60/' inventory/hosts.example.yml > inventory/hosts.yml
mkdir -p inventory/group_vars/app
cp vault.example.yml inventory/group_vars/app/vault.yml
```

Set your own passwords and [ntfy](https://ntfy.sh) address in `vault.yml`, then encrypt it:

```bash
ansible-vault encrypt inventory/group_vars/app/vault.yml
```

### 3. Install

```bash
ssh -i ~/.ssh/secure-app-deploy ops@192.168.122.60 true   # accept the host key
ansible-playbook site.yml --ask-vault-pass
```

The server deploys the app within about 5 minutes. Add `192.168.122.60 rss.lab.test` to `/etc/hosts` and open <https://rss.lab.test>. The lab certificate isn't publicly trusted, so the browser shows a warning.

To deploy your own fork, change `deploy_repo` in [`roles/deploy/defaults/main.yml`](ansible/roles/deploy/defaults/main.yml).

## Operations

Run these on the server:

| Task | Command |
|---|---|
| Deploy now | `sudo systemctl start deploy-app` |
| Show deploy history | `sudo journalctl -u deploy-app` |
| Back up now | `sudo systemctl start backup-db` |
| Restore the latest backup | `sudo /usr/local/sbin/restore-db latest` |

`scripts/fetch-backups.sh` copies all backups to your own computer.

## Project structure

```text
ansible/        playbook and one role per concern
app/            Docker Compose file and Caddy config
lab/            script to create a test VM
reports/        Lynis results before and after hardening
scripts/        Lynis scan, image scan, backup download
```

## Design decisions

- **Pull instead of push.** No SSH key or open port for CI, and no self-hosted runner, which would be unsafe on a public repository.
- **Docker Compose instead of Kubernetes.** One server and three containers don't need an orchestrator.
- **Rollback covers code, not data.** The database is saved before every app release, but restoring it is a manual decision, because it would drop newer data.
- **No perfect Lynis score.** Some of the remaining suggestions don't suit a small server, and turning off IP forwarding would break Docker.

## Before using it in production

- Store encrypted copies of the backups off the server.
- Add monitoring from outside, since this check can't report that the whole server is down.
- Use the hosting provider's firewall as well, because published Docker ports bypass firewalld.
- Send logs to a separate server, and alert on failed backups and deploys.
- Set up a second admin key and a staging server.
- Plan Docker Engine updates, which the automatic security updates don't cover.

## Author

Doshant Jumnah, DevOps engineer · [GitHub](https://github.com/djumnah)

## License

[MIT](LICENSE)
