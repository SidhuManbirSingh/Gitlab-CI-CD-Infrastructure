#!/bin/bash
set -euo pipefail

DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="./backups/$DATE"
mkdir -p "$BACKUP_DIR"

echo "Creating official GitLab application backup..."
# This safely backs up the DB, Git repos, and attachments into a single tar within the container
docker exec -t gitlab-ce gitlab-backup create

echo "Resolving GitLab config volume name..."
CONFIG_VOLUME=$(docker inspect -f '{{ range .Mounts }}{{ if eq .Destination "/etc/gitlab" }}{{ .Name }}{{ end }}{{ end }}' gitlab-ce || true)
CONFIG_VOLUME=${CONFIG_VOLUME:-docker_gitlab_config}

echo "Backing up critical configuration files (gitlab.rb & secrets.json) from volume: $CONFIG_VOLUME..."
# GitLab backups DO NOT include the configuration and encryption keys. We must back them up manually.
docker run --rm \
  -v "${CONFIG_VOLUME}:/etc/gitlab:ro" \
  -v "$(pwd)/backups:/backup" \
  alpine tar czf "/backup/$DATE/gitlab_config.tar.gz" /etc/gitlab

echo "Backup complete. Application tar is inside the gitlab_data volume; config is located in $BACKUP_DIR."
