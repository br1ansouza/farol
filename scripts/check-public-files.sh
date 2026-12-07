#!/bin/bash
# Falha se algum arquivo que nunca deveria ser público estiver versionado:
# contexto local, ambiente, chaves, dumps. O .gitignore evita o acidente; isto
# confere que ninguém passou por cima dele.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

proibidos='(^|/)(CLAUDE(\.local)?\.md|DESIGN\.md|BACKLOG\.md|[^/]*\.local\.md|\.env(\.[^/]*)?|keystore\.properties|google-services\.json|secrets\.[^/]*|id_rsa[^/]*)$|\.(pem|key|p12|pfx|jks|keystore|gpg|sql|dump|sqlite3|db)$|^docs/(ARCHITECTURE|PROGRESS)\.md$|(^|/)\.claude/'
permitidos='(^|/)\.env\.example$'

achados="$(git ls-files | grep -E "$proibidos" | grep -Ev "$permitidos" || true)"

if [ -n "$achados" ]; then
  echo "Arquivos que não podem estar no repositório:"
  echo "$achados"
  exit 1
fi

echo "Nenhum arquivo privado versionado."
