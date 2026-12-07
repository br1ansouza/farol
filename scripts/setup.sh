#!/bin/bash
# Prepara o ambiente local: hooks do git, banco, dependências do back e do front.
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

git config core.hooksPath .githooks

[ -f .env ] || cp .env.example .env

docker compose up -d --wait

(cd backend && mix setup)
(cd frontend && bun install --frozen-lockfile)

echo "Pronto. Back: cd backend && mix phx.server. Front: cd frontend && bun run dev."
