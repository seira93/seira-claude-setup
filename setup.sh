#!/bin/bash
set -euo pipefail

# ============================================================
#  seira-claude-setup
#  Claude Code 開発環境セットアップスクリプト
#
#  構成:
#    1. Everything Claude Code (ECC) プラグイン
#    2. cc-company 仮想会社プラグイン
#    3. ECC + company 連携パッチ
# ============================================================

CLAUDE_DIR="$HOME/.claude"
SETTINGS_FILE="$CLAUDE_DIR/settings.json"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# --- Colors ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info()  { echo -e "${BLUE}[INFO]${NC}  $1"; }
ok()    { echo -e "${GREEN}[OK]${NC}    $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $1"; }
err()   { echo -e "${RED}[ERROR]${NC} $1"; }

# ============================================================
#  Step 0: 前提条件チェック
# ============================================================
check_prerequisites() {
  echo ""
  echo "=========================================="
  echo "  seira-claude-setup"
  echo "  Claude Code 開発環境セットアップ"
  echo "=========================================="
  echo ""

  # Claude Code CLI
  if ! command -v claude &> /dev/null; then
    err "Claude Code CLI が見つかりません"
    echo ""
    echo "  インストール方法:"
    echo "    npm install -g @anthropic-ai/claude-code"
    echo ""
    echo "  詳細: https://docs.anthropic.com/en/docs/claude-code"
    exit 1
  fi
  ok "Claude Code CLI 検出"

  # Node.js
  if ! command -v node &> /dev/null; then
    err "Node.js が見つかりません (フック実行に必要)"
    exit 1
  fi
  ok "Node.js $(node --version) 検出"

  # jq (JSON操作)
  if ! command -v jq &> /dev/null; then
    warn "jq が見つかりません。設定ファイルの自動マージに必要です"
    echo "  インストール: brew install jq (macOS) / apt install jq (Linux)"
    exit 1
  fi
  ok "jq 検出"

  # ~/.claude ディレクトリ
  if [ ! -d "$CLAUDE_DIR" ]; then
    info "~/.claude ディレクトリを作成します"
    mkdir -p "$CLAUDE_DIR"
  fi
  ok "~/.claude ディレクトリ確認"
}

# ============================================================
#  Step 1: ECC (Everything Claude Code) インストール
# ============================================================
install_ecc() {
  echo ""
  info "=== Step 1/4: Everything Claude Code (ECC) ==="

  # ECC が既にインストールされているか確認
  if claude plugins list 2>/dev/null | grep -q "everything-claude-code"; then
    ok "ECC は既にインストール済み"
    return 0
  fi

  info "ECC をインストールしています..."
  if claude plugins install everything-claude-code 2>/dev/null; then
    ok "ECC インストール完了"
  else
    warn "自動インストールに失敗しました"
    echo ""
    echo "  手動でインストールしてください:"
    echo "    claude plugins install everything-claude-code"
    echo ""
    read -rp "インストール後に Enter を押してください... "
  fi
}

# ============================================================
#  Step 2: cc-company プラグインインストール
# ============================================================
install_company() {
  echo ""
  info "=== Step 2/4: cc-company (仮想会社プラグイン) ==="

  # cc-company マーケットプレイス登録 + インストール
  if claude plugins list 2>/dev/null | grep -q "company@cc-company"; then
    ok "cc-company は既にインストール済み"
    return 0
  fi

  # マーケットプレイス追加
  info "cc-company マーケットプレイスを登録しています..."
  add_marketplace_to_settings

  info "cc-company をインストールしています..."
  if claude plugins install company@cc-company 2>/dev/null; then
    ok "cc-company インストール完了"
  else
    warn "自動インストールに失敗しました"
    echo ""
    echo "  手動でインストールしてください:"
    echo "    1. claude plugins marketplace add cc-company --repo Shin-sibainu/cc-company"
    echo "    2. claude plugins install company@cc-company"
    echo ""
    read -rp "インストール後に Enter を押してください... "
  fi
}

# ============================================================
#  Step 3: settings.json にマーケットプレイスを追加
# ============================================================
add_marketplace_to_settings() {
  if [ ! -f "$SETTINGS_FILE" ]; then
    # settings.json が存在しない場合、最小限の設定を作成
    cat > "$SETTINGS_FILE" << 'SETTINGS_EOF'
{
  "extraKnownMarketplaces": {
    "cc-company": {
      "source": {
        "source": "github",
        "repo": "Shin-sibainu/cc-company"
      }
    }
  },
  "enabledPlugins": {
    "company@cc-company": true
  }
}
SETTINGS_EOF
    ok "settings.json を新規作成"
    return 0
  fi

  # 既に cc-company がある場合はスキップ
  if jq -e '.extraKnownMarketplaces["cc-company"]' "$SETTINGS_FILE" &> /dev/null; then
    ok "cc-company マーケットプレイスは登録済み"
    return 0
  fi

  # settings.json にマージ
  local tmp
  tmp=$(mktemp)
  jq '.extraKnownMarketplaces["cc-company"] = {
    "source": {
      "source": "github",
      "repo": "Shin-sibainu/cc-company"
    }
  } | .enabledPlugins["company@cc-company"] = true' "$SETTINGS_FILE" > "$tmp"
  mv "$tmp" "$SETTINGS_FILE"
  ok "settings.json にマーケットプレイスを追加"
}

# ============================================================
#  Step 4: ECC + company 連携パッチ適用
# ============================================================
apply_patches() {
  echo ""
  info "=== Step 3/4: ECC + company 連携パッチ ==="

  local hooks_dir="$CLAUDE_DIR/scripts/hooks"

  if [ ! -d "$hooks_dir" ]; then
    warn "ECC フックディレクトリが見つかりません ($hooks_dir)"
    warn "ECC インストール後に再度実行してください"
    return 1
  fi

  # --- Patch 1: quality-gate.js ---
  local qg="$hooks_dir/quality-gate.js"
  if [ -f "$qg" ]; then
    if grep -q '\.company' "$qg"; then
      ok "quality-gate.js は既にパッチ済み"
    else
      # .company/ 内のファイルをスキップする早期リターンを追加
      sed -i.bak '/\/\/ Resolve to absolute path/a\
\
  // Skip .company/ directory — managed by cc-company plugin, not source code\
  if (/[/\\\\]\\.company[/\\\\]/.test(filePath)) {\
    return;\
  }' "$qg"
      rm -f "${qg}.bak"
      ok "quality-gate.js にパッチ適用"
    fi
  else
    warn "quality-gate.js が見つかりません"
  fi

  # --- Patch 2: doc-file-warning.js ---
  local dfw="$hooks_dir/doc-file-warning.js"
  if [ -f "$dfw" ]; then
    if grep -q '\.company' "$dfw"; then
      ok "doc-file-warning.js は既にパッチ済み"
    else
      # STRUCTURED_DIRS に .company を追加
      sed -i.bak 's/|memory)\//|memory|\\.company)\//' "$dfw"
      rm -f "${dfw}.bak"
      ok "doc-file-warning.js にパッチ適用"
    fi
  else
    warn "doc-file-warning.js が見つかりません"
  fi
}

# ============================================================
#  Step 5: 動作確認
# ============================================================
verify_installation() {
  echo ""
  info "=== Step 4/4: 動作確認 ==="

  local all_ok=true

  # ECC チェック
  if [ -d "$CLAUDE_DIR/scripts/hooks" ] && [ -d "$CLAUDE_DIR/rules" ]; then
    ok "ECC: フック・ルール検出"
  else
    warn "ECC: 一部コンポーネントが見つかりません"
    all_ok=false
  fi

  # cc-company チェック
  if [ -d "$CLAUDE_DIR/plugins/cache/cc-company" ]; then
    ok "cc-company: プラグイン検出"
  else
    warn "cc-company: プラグインが見つかりません"
    all_ok=false
  fi

  # パッチチェック
  local qg="$CLAUDE_DIR/scripts/hooks/quality-gate.js"
  local dfw="$CLAUDE_DIR/scripts/hooks/doc-file-warning.js"
  if [ -f "$qg" ] && grep -q '\.company' "$qg" && \
     [ -f "$dfw" ] && grep -q '\.company' "$dfw"; then
    ok "連携パッチ: 適用済み"
  else
    warn "連携パッチ: 未適用"
    all_ok=false
  fi

  echo ""
  echo "=========================================="
  if [ "$all_ok" = true ]; then
    echo -e "  ${GREEN}セットアップ完了!${NC}"
  else
    echo -e "  ${YELLOW}一部の手順が未完了です${NC}"
    echo "  上記の WARN メッセージを確認してください"
  fi
  echo "=========================================="
  echo ""
  echo "  使い方:"
  echo "    /company  ... 仮想会社を構築・秘書に相談"
  echo "    /plan     ... 実装計画の作成"
  echo "    /tdd      ... テスト駆動開発"
  echo "    /verify   ... コード検証"
  echo ""
  echo "  初回は /company で秘書とのオンボーディングから"
  echo "  始めてください。"
  echo ""
}

# ============================================================
#  アンインストール
# ============================================================
uninstall() {
  echo ""
  echo "=========================================="
  echo "  アンインストール"
  echo "=========================================="
  echo ""
  warn "以下を削除します:"
  echo "  - cc-company プラグイン"
  echo "  - 連携パッチ (ECC本体は残ります)"
  echo ""
  read -rp "続行しますか? (y/N): " confirm
  if [[ "$confirm" != [yY] ]]; then
    echo "キャンセルしました"
    exit 0
  fi

  # cc-company アンインストール
  claude plugins uninstall company@cc-company 2>/dev/null || true
  info "cc-company を削除しました"

  # パッチの復元は ECC 再インストールで行う
  info "パッチの復元は ECC の再インストール/更新で行えます:"
  echo "  claude plugins update everything-claude-code"

  ok "アンインストール完了"
}

# ============================================================
#  メイン
# ============================================================
main() {
  case "${1:-install}" in
    install)
      check_prerequisites
      install_ecc
      install_company
      apply_patches
      verify_installation
      ;;
    patch)
      info "パッチのみ適用します"
      apply_patches
      ok "完了"
      ;;
    verify)
      verify_installation
      ;;
    uninstall)
      uninstall
      ;;
    *)
      echo "使い方: $0 [install|patch|uninstall|verify]"
      echo ""
      echo "  install    全セットアップ (デフォルト)"
      echo "  patch      連携パッチのみ適用"
      echo "  verify     インストール状態の確認"
      echo "  uninstall  cc-company とパッチを削除"
      exit 1
      ;;
  esac
}

main "$@"
