#!/usr/bin/env bash
# Open-Gemma4 - roda o Gemma 4 12B em qualquer Linux ou macOS, so com a CPU.
#
# Uso:
#   ./gemma.sh                  # instala (se precisar) e abre o chat no terminal
#   ./gemma.sh server           # sobe a interface web + API em http://localhost:8080
#   ./gemma.sh info             # mostra o que foi detectado na maquina
#   QUANT=Q3_K_M ./gemma.sh     # forca uma versao especifica do modelo
#   (tambem aceita CTX=, THREADS=, PORT=)
#
# Instalacao em uma linha:
#   curl -fsSL https://raw.githubusercontent.com/OpenWorld-lab/Open-Gemma4/main/gemma.sh | bash
set -euo pipefail

MODE="${1:-chat}"
LLAMA_TAG="b13081"
PORT="${PORT:-8080}"

# nome | repo | arquivo | tamanho GB | RAM minima GB  (da melhor para a mais leve)
MODELS="
Q6_K|unsloth/gemma-4-12b-it-GGUF|gemma-4-12b-it-Q6_K.gguf|9.8|24
Q5_K_M|unsloth/gemma-4-12b-it-GGUF|gemma-4-12b-it-Q5_K_M.gguf|8.4|20
QAT_Q4|google/gemma-4-12B-it-qat-q4_0-gguf|gemma-4-12b-it-qat-q4_0.gguf|7.0|14
Q3_K_M|unsloth/gemma-4-12b-it-GGUF|gemma-4-12b-it-Q3_K_M.gguf|5.7|10
IQ2_M|unsloth/gemma-4-12b-it-GGUF|gemma-4-12b-it-UD-IQ2_M.gguf|4.2|8
E4B|google/gemma-4-E4B-it-qat-q4_0-gguf|gemma-4-E4B_q4_0-it.gguf|5.2|99
E2B|google/gemma-4-E2B-it-qat-q4_0-gguf|gemma-4-E2B_q4_0-it.gguf|3.4|0
"

# Pasta de instalacao: ao lado do script, ou ~/open-gemma4 quando rodado via "curl | bash".
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
else
  ROOT="$HOME/open-gemma4"
fi
BIN="$ROOT/bin"; MODELDIR="$ROOT/models"
mkdir -p "$BIN" "$MODELDIR"

say()  { printf '\033[36m[open-gemma4]\033[0m %s\n' "$*"; }
warn() { printf '\033[33m[open-gemma4]\033[0m %s\n' "$*"; }
die()  { printf '\033[31m[open-gemma4]\033[0m %s\n' "$*" >&2; exit 1; }

download() { # url destino  (-C - continua downloads interrompidos)
  curl -L --fail --retry 5 --retry-delay 3 -C - -o "$2.part" "$1" || die "Falha ao baixar $1"
  mv -f "$2.part" "$2"
}

# ---------- deteccao da maquina ----------
OS="$(uname -s)"; ARCH="$(uname -m)"
case "$OS" in
  Linux)
    RAM_KB=$(awk '/MemTotal/ {print $2}' /proc/meminfo)
    RAM_GB=$(awk "BEGIN{printf \"%.1f\", $RAM_KB/1048576}")
    CORES=$(lscpu -p=core,socket 2>/dev/null | grep -v '^#' | sort -u | wc -l || true)
    [ "${CORES:-0}" -gt 0 ] || CORES=$(nproc)
    CPU_NAME=$(awk -F: '/model name/ {print $2; exit}' /proc/cpuinfo | sed 's/^ *//')
    case "$ARCH" in x86_64|amd64) ASSET="ubuntu-x64";; aarch64|arm64) ASSET="ubuntu-arm64";; *) die "Arquitetura $ARCH nao suportada";; esac
    ;;
  Darwin)
    RAM_GB=$(awk "BEGIN{printf \"%.1f\", $(sysctl -n hw.memsize)/1073741824}")
    CORES=$(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || sysctl -n hw.physicalcpu)
    CPU_NAME=$(sysctl -n machdep.cpu.brand_string)
    case "$ARCH" in arm64) ASSET="macos-arm64";; *) ASSET="macos-x64";; esac
    ;;
  *) die "Sistema $OS nao suportado (no Windows use gemma.ps1)";;
esac
FREE_GB=$(df -Pk "$ROOT" | awk 'NR==2 {printf "%.1f", $4/1048576}')
RAM_INT=${RAM_GB%.*}

pick=""
while IFS='|' read -r name repo file size minram; do
  [ -z "$name" ] && continue
  if [ -n "${QUANT:-}" ]; then
    [ "$name" = "$QUANT" ] && { pick="$name|$repo|$file|$size"; break; }
  elif [ "$RAM_INT" -ge "$minram" ]; then
    pick="$name|$repo|$file|$size"; break
  fi
done <<< "$MODELS"
[ -n "$pick" ] || die "Quant desconhecido: ${QUANT:-}. Opcoes: Q6_K, Q5_K_M, QAT_Q4, Q3_K_M, IQ2_M, E4B, E2B"
IFS='|' read -r M_NAME M_REPO M_FILE M_SIZE <<< "$pick"

THREADS="${THREADS:-$CORES}"
if [ -z "${CTX:-}" ]; then
  if [ "$RAM_INT" -ge 20 ]; then CTX=8192; elif [ "$RAM_INT" -ge 10 ]; then CTX=4096; else CTX=2048; fi
fi

say "CPU: $CPU_NAME ($CORES nucleos, $OS $ARCH)"
say "RAM: $RAM_GB GB | Disco livre: $FREE_GB GB"
say "Modelo escolhido: Gemma 4 12B $M_NAME (~$M_SIZE GB) | contexto $CTX | $THREADS threads"
[ "$RAM_INT" -lt 8 ] && warn "Menos de 8 GB de RAM: escolhi o Gemma 4 E2B, a versao pequena, para caber na memoria."
[ "$MODE" = "info" ] && exit 0

# ---------- llama.cpp ----------
if [ ! -x "$BIN/llama-server" ]; then
  TGZ="llama-$LLAMA_TAG-bin-$ASSET.tar.gz"
  say "Baixando llama.cpp ($TGZ)..."
  download "https://github.com/ggml-org/llama.cpp/releases/download/$LLAMA_TAG/$TGZ" "$ROOT/$TGZ"
  TMP="$ROOT/llama-tmp"; rm -rf "$TMP"; mkdir -p "$TMP"
  tar -xzf "$ROOT/$TGZ" -C "$TMP"
  SRC="$(dirname "$(find "$TMP" -name llama-server -type f | head -n1)")"
  [ -n "$SRC" ] || die "llama-server nao encontrado no pacote"
  cp -a "$SRC"/. "$BIN"/
  rm -rf "$TMP" "$ROOT/$TGZ"
fi

# ---------- modelo ----------
MODEL_PATH="$MODELDIR/$M_FILE"
if [ ! -f "$MODEL_PATH" ]; then
  awk "BEGIN{exit !($FREE_GB < $M_SIZE + 1)}" && die "Disco cheio: precisa de ~$M_SIZE GB + 1 livres, tem $FREE_GB GB."
  say "Baixando o modelo ($M_SIZE GB). Se a internet cair, rode de novo que ele continua de onde parou."
  download "https://huggingface.co/$M_REPO/resolve/main/$M_FILE" "$MODEL_PATH"
fi

# ---------- rodar (so CPU: -ngl 0) ----------
COMMON=(-m "$MODEL_PATH" -c "$CTX" -t "$THREADS" -ngl 0 --jinja)
if [ "$MODE" = "server" ]; then
  say "Abra http://localhost:$PORT no navegador (Ctrl+C para parar)."
  exec "$BIN/llama-server" "${COMMON[@]}" --host 127.0.0.1 --port "$PORT"
else
  say "Chat no terminal. Digite /exit para sair."
  exec "$BIN/llama-cli" "${COMMON[@]}" </dev/tty
fi
