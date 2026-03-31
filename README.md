# seira-claude-setup

Claude Code の開発環境を一発で構築するセットアップパッケージ。

## 何がインストールされるか

| コンポーネント | 説明 |
|---------------|------|
| **Everything Claude Code (ECC)** | 60+ スキル、30 エージェント、自動フォーマット・品質チェック・セッション管理フック |
| **cc-company** | 仮想会社組織プラグイン。秘書が窓口として TODO管理・壁打ち・部署運営を行う |
| **連携パッチ** | ECC のフックが `.company/` 内のファイルに不要なチェックを走らせないよう調整 |

## 前提条件

- [Claude Code CLI](https://docs.anthropic.com/en/docs/claude-code) がインストール済み
- Node.js 18+
- jq (`brew install jq` / `apt install jq`)

## インストール

```bash
git clone https://github.com/seira93/seira-claude-setup.git
cd seira-claude-setup
chmod +x setup.sh
./setup.sh
```

## コマンド

```bash
./setup.sh              # フルインストール (デフォルト)
./setup.sh install      # フルインストール
./setup.sh patch        # ECC + company 連携パッチのみ適用
./setup.sh verify       # インストール状態の確認
./setup.sh uninstall    # cc-company とパッチを削除 (ECC は残る)
```

## インストール後

### 初回セットアップ

Claude Code を起動して `/company` と入力すると、秘書とのオンボーディングが始まります。

```
$ claude
> /company
```

秘書が以下をヒアリングして、あなた専用の組織を構築します:
- 事業・活動内容
- ミッション・目標
- 困っていること
- 必要な部署の選択

### 主要スキル一覧

| コマンド | 用途 |
|---------|------|
| `/company` | 秘書に相談 (TODO、壁打ち、部署運営) |
| `/plan` | 実装計画の作成 |
| `/tdd` | テスト駆動開発 |
| `/verify` | コード品質検証 |
| `/code-review` | コードレビュー |
| `/docs` | ライブラリのドキュメント検索 |
| `/save-session` | セッション状態の保存 |

### ECC と company の棲み分け

```
業務管理 (TODO, 壁打ち, 企画)  →  /company
コード品質 (テスト, レビュー)   →  /tdd, /verify, /code-review
実装計画                       →  /plan
```

開発部署（engineering）は要件整理・設計ドキュメントまで。
実際のコーディングは ECC のワークフローで実行します。

## 構成詳細

### ECC (Everything Claude Code)

- **ソース**: [affaan-m/everything-claude-code](https://github.com/affaan-m/everything-claude-code)
- **フック**: PreToolUse / PostToolUse / Stop / SessionStart に自動品質チェック
- **ルール**: coding-style, testing, security, git-workflow 等 (多言語対応)
- **エージェント**: planner, architect, tdd-guide, code-reviewer, security-reviewer 等

### cc-company

- **ソース**: [Shin-sibainu/cc-company](https://github.com/Shin-sibainu/cc-company)
- **機能**: `.company/` フォルダに仮想組織を構築し、秘書 → CEO → 各部署の流れで業務を管理

### 連携パッチ

| ファイル | 変更内容 |
|---------|---------|
| `quality-gate.js` | `.company/` 内ファイルのフォーマットチェックをスキップ |
| `doc-file-warning.js` | `.company/` を構造化ディレクトリとして認識 |

## ECC アップデート後の注意

ECC をアップデートするとパッチが上書きされる場合があります。
その場合は以下で再適用してください:

```bash
./setup.sh patch
```

## アンインストール

```bash
./setup.sh uninstall
```

ECC 本体は残ります。ECC も削除する場合:

```bash
claude plugins uninstall everything-claude-code
```

## トラブルシューティング

### `claude plugins install` が失敗する

Claude Code を一度起動してログイン後に再実行してください。

### パッチが適用されない

ECC がインストールされていない可能性があります:
```bash
./setup.sh verify
```

### フックが重い

ECC のフックプロファイルを `minimal` に変更:
```bash
export ECC_HOOK_PROFILE=minimal
```

または `~/.claude/settings.json` の `env` に追加:
```json
{
  "env": {
    "ECC_HOOK_PROFILE": "minimal"
  }
}
```
