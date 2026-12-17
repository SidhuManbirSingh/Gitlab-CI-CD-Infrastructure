# Backup & Disaster Recovery Guide

This document describes how to back up and restore the self-hosted GitLab CE stack, covering both the **application data** (Git repositories, PostgreSQL database, CI artifacts, attachments) and **instance configuration & encryption keys** (`gitlab.rb`, `gitlab-secrets.json`).

> **Why two backups are required:** GitLab's built-in `gitlab-backup create` command intentionally excludes `/etc/gitlab/gitlab.rb` and `/etc/gitlab/gitlab-secrets.json` for security reasons. Without `gitlab-secrets.json`, encrypted database columns (2FA secrets, CI variables, runner tokens) cannot be decrypted after a restore.

---

## 1. Automated Backup (Docker Compose)

The repository includes [`scripts/backup.sh`](../scripts/backup.sh), which performs both steps automatically:

```bash
# Run from the repository root
./scripts/backup.sh
```

What `scripts/backup.sh` does:
1. Executes `docker exec -t gitlab-ce gitlab-backup create` to create a timestamped application tarball inside the `gitlab_data` volume (`/var/opt/gitlab/backups/<TIMESTAMP>_gitlab_backup.tar`).
2. Dynamically resolves the Docker volume mounted at `/etc/gitlab` via `docker inspect` (defaulting to `docker_gitlab_config`).
3. Archives `/etc/gitlab` into `./backups/<DATE>/gitlab_config.tar.gz` using a temporary `alpine` container.

---

## 2. Manual Backup (Kubernetes)

When running on Kubernetes (`gitlab` namespace), run the equivalent commands against the running `gitlab` pod:

```bash
# 1. Create the GitLab application backup inside the pod
kubectl -n gitlab exec deploy/gitlab -- gitlab-backup create

# 2. List the generated backup file
kubectl -n gitlab exec deploy/gitlab -- ls -lh /var/opt/gitlab/backups/

# 3. Copy the application backup and /etc/gitlab config to your local backups/ folder
mkdir -p ./backups/k8s-$(date +%Y%m%d)
kubectl -n gitlab exec deploy/gitlab -- tar czf - /etc/gitlab > ./backups/k8s-$(date +%Y%m%d)/gitlab_config.tar.gz
kubectl -n gitlab cp $(kubectl -n gitlab get pod -l app=gitlab -o jsonpath='{.items[0].metadata.name}'):/var/opt/gitlab/backups/ ./backups/k8s-$(date +%Y%m%d)/
```

---

## 3. Disaster Recovery / Restore Procedure

> **Version rule:** GitLab backups can only be restored onto the **exact same GitLab CE version** (`gitlab/gitlab-ce:17.9.1-ce.0`) that created them.

### Step 1 — Restore Configuration & Secrets

Extract `gitlab_config.tar.gz` back into `/etc/gitlab` on the target container/pod and apply the configuration:

```bash
# Docker Compose example
docker cp ./backups/<DATE>/gitlab_config.tar.gz gitlab-ce:/tmp/gitlab_config.tar.gz
docker exec -it gitlab-ce tar xzf /tmp/gitlab_config.tar.gz -C /
docker exec -it gitlab-ce gitlab-ctl reconfigure
```

*(For Kubernetes, replace `docker exec -it gitlab-ce` with `kubectl -n gitlab exec -it deploy/gitlab --` and `docker cp` with `kubectl -n gitlab cp`.)*

### Step 2 — Place the Application Backup Archive

Ensure the application backup tarball is in `/var/opt/gitlab/backups/` and owned by `git:git`:

```bash
docker cp ./backups/<TIMESTAMP>_gitlab_backup.tar gitlab-ce:/var/opt/gitlab/backups/
docker exec -it gitlab-ce chown git:git /var/opt/gitlab/backups/<TIMESTAMP>_gitlab_backup.tar
```

### Step 3 — Stop Database-Connected Processes

Stop `puma` and `sidekiq` before restoring so no active connections modify the database mid-restore:

```bash
docker exec -it gitlab-ce gitlab-ctl stop puma
docker exec -it gitlab-ce gitlab-ctl stop sidekiq
docker exec -it gitlab-ce gitlab-ctl status
```

### Step 4 — Run the GitLab Restore

Pass the backup timestamp prefix (everything before `_gitlab_backup.tar`):

```bash
docker exec -it gitlab-ce gitlab-backup restore BACKUP=<TIMESTAMP>
```

Confirm the interactive prompts when asked to overwrite the database.

### Step 5 — Restart and Verify Integrity

```bash
docker exec -it gitlab-ce gitlab-ctl restart
docker exec -it gitlab-ce gitlab-rake gitlab:check SANITIZE=true
```

---

## 4. Production Recommendations

- **Schedule backups automatically** via cron or a Kubernetes `CronJob` rather than manual runs.
- **Store backups off-site** (e.g., AWS S3, GCS, or encrypted remote storage) — local `./backups/` protects against container loss, not host disk failure.
- **Test restores periodically** in a staging environment to verify that both the application tarball and `gitlab_config.tar.gz` are valid and complete.
