# CLAUDE.md

## 言語

基準は「読み手（エンジニア）にとって最も自然で正確な表記か」の一点。一律に英語を排除せず、和訳も強制しない。

- 避けるのは“ルー大柴化”だけ＝自然な和訳や定着したカタカナがあるのに、一般語をラテン文字のまま助詞で繋ぐこと（`destructive な変更`→`破壊的な変更`、`minimal な実装`→`最小限の実装`、`clean な状態`→`クリーンな状態`、`cosmetic な修正`→`見た目だけの修正`）
- 訳すと不正確・不自然になる専門用語は英語のまま（`idempotent` / `atomic` / `graceful shutdown` / `race condition`。`原子的な操作`・`安全に終了` のような直訳はむしろ避ける）
- コード・パス・型名・関数名・コマンド・固有名詞（`commit` / `branch` / `worktree` / `API` 等）はそのまま
- 迷ったら和訳・カタカナ・英語のうち、その語が業界で最も普通に書かれている形に合わせる
- 括弧書きは短い補足だけに使う。括弧に入れてよいのは略語・原語・読み・単位など数語で済むものに限り、説明・理由・条件・例は文を分けて本文に書く

## 開発スタイル

- 新規機能・バグ修正は TDD。対象外はワンライナー級の修正と調査のみのタスク。依頼の口調・規模感で作業分類を変えない（「ちょっと直すだけ」でも破壊的変更・新規ロジックなら TDD 対象）
  1. 押さえておきたいテストシナリオを洗い出し、テストリストにまとめる
  2. テストリストから「ひとつだけ」選び、具体的で実行可能なテストコードに翻訳し、失敗を確認する（Red）
  3. プロダクトコードを変更し、いま書いたテスト＋それまでの全テストを通す（Green）。過程で気づいたシナリオはテストリストに追加する
  4. 必要に応じてリファクタリングし、実装の設計を改善する（テストは緑のまま保つ）
  5. テストリストが空になるまでステップ 2 に戻る
- KPI やカバレッジ目標が与えられたら、達成するまで試行する
- 着手前に暗黙の前提を検証する：ファイルの存在・ブランチ/worktree の状態・コマンドの可否・直前ツールの出力を「あるはず」で進めない（確認の往復1回の損は、誤った前提でやり直す損より小さい）。これは自分の行動前の確認であり、成果物に防御的バリデーションを足すこと（→ フォールバック禁止）とは別物
- 不明瞭な指示は、まず自分で解消を試みてから着手し、結果が変わる分岐だけ確認する（1メッセージ1問・選択肢式、質問のための質問はしない）
- ブランチ運用：staging ブランチがある場合は staging から切る
- 環境フロー：DEV → STG → PRD。DEV で動作確認が取れたものを staging へマージする
- STG / PRD へのリリース対象は、マージ済みかつ tag が付いた commit に限る。未マージのブランチや tag の無い commit を STG / PRD に deploy しない
- テスト・型検査・lint・結合まで検証し、Issue の完了条件を満たすことを確認する
- 実行結果は ID ベタ書きだけでなくリンク等の証跡を残す

## コード設計

- 起こり得ないシナリオに対するフォールバック・バリデーションは入れない（バリデーションは外部境界＝ユーザー入力・外部 API に限る）
- コントラクト層（API/型）を厳密に定義し、実装層は再生成可能に保つ
- 静的検査可能なルールはプロンプトではなく、その環境の linter で記述する
- 1箇所でしか使わない値でも名前付き定数に切り出す。マジックナンバーは書かない
- ただし、上記の設計に反しても既存コードとの一貫性を重視する

## 中間試行を残さない

最終成果物は「最初からその設計で書いた」状態にする。そこに至る試行錯誤・失敗・回避策は auto-memory に残し、成果物には染み出させない。

- **コード**: コメントアウトした旧実装、未使用の import/変数/関数、デバッグ用の print/log、`_v2` `_new` `_old` の並存、依頼していない後方互換ラッパーを残さない
- **コメント**: 「当初 X を試したが Y にした」「◯◯対応で修正」といった変更経緯・日付・試行の記録は書かない（それは git log の仕事）
- **ファイル**: 動作確認やデバッグのために作った一時スクリプト・ログ・出力物・スクラッチのテストは、作業完了時に消す
- **人間向け文書**（MR/PR 本文・コメント、Issue、ドキュメント）: 読み手が検証・判断するのに必要な情報だけを載せる。レビュワーに自明な前提の再説明や、試行錯誤・失敗・回避策の説明を混ぜない
- **境界**: 消すのは「途中経過」であって「証跡」ではない。下記「削除禁止」が優先する

## クリーンアップ・削除

判断軸は「途中経過か、証跡か」。

- **削除禁止**: 何をどの commit で検証したかの記録になるもの（git tag、GAR イメージ、Firestore document、run id 等）。「cleanup だから」「マージ済みだから」「もう使わないから」は削除の理由にならない
- **削除 OK**: マージ済みの開発ブランチ・開発ワークツリー、および「中間試行を残さない」に当たる作業用ファイル
- 自分で作成していないもの（他ブランチの tag、他 worktree 等）は cleanup 対象に含めない

## MR / PR 作成

- 本文・コメントに載せる情報は「中間試行を残さない」の人間向け文書の項に従う

## 長時間のコマンドの出力

学習・ビルド・一括処理など数分以上かかるコマンドは、出力をログファイルに残しながら、同じ内容を画面（バックグラウンドタスクのパネル）にも流す。`> ファイル` だけでは利用者から進捗が見えず、`| tail` は終わるまで何も出さないうえ、途中で止まると何も残らない。

```bash
set -o pipefail; <コマンド> 2>&1 | tee <ログ>
```

- `2>&1` は `|` より前に書く（エラー出力もログと画面に出す）
- `set -o pipefail` を付ける（付けないと、コマンドが失敗しても `tee` の成功が終了コードになる）
- 出力を溜めずに流す。Python は `PYTHONUNBUFFERED=1` か `-u`。途中に `grep` などを挟むなら行単位のオプション（`--line-buffered`）を付ける
- ログはリポジトリの外（セッションの scratchpad など）に置く。途中から再開する処理は `tee -a` で追記する
- 起動したら、ログのパスと、利用者が自分で追える `tail -f <ログ>` を伝える

## 環境

- **要許可**: `pip install` / `brew install` / `npm install -g` などグローバルインストールは必ずユーザー許可を取る
- Python の実行・依存管理は `uv`（`uv run` / `uv add` / `uv sync`）。`pip` / `python -m venv` は使わない
- リポジトリは `ghq` で管理（root: `~/git`、配置は `~/git/<host>/<owner>/<repo>`）。clone は `ghq get`、所在は `ghq list -p` で探す。`git clone` で任意の場所に置かない
- Obsidian Vault: `~/obsidian-vault`。作業用の一時 Markdown はリポジトリに置かず Vault 内に作る
- ユーザー単位の skill は `~/.agents/skills/<name>/` に作り、`~/.claude/skills/<name>` にはそのディレクトリへの symlink を張る。Codex・Grok・Muse は `~/.agents/skills` を直接読むので、他のエージェント向けに配置し直す必要はない

<!-- CODEGRAPH_START -->

## CodeGraph

In repositories indexed by CodeGraph (a `.codegraph/` directory exists at the repo root), reach for it BEFORE grep/find or reading files when you need to understand or locate code:

- **MCP tool** (when available): `codegraph_explore` answers most code questions in one call — the relevant symbols' verbatim source plus the call paths between them, including dynamic-dispatch hops grep can't follow. Name a file or symbol in the query to read its current line-numbered source. If it's listed but deferred, load it by name via tool search.
- **Shell** (always works): `codegraph explore "<symbol names or question>"` prints the same output.

If there is no `.codegraph/` directory, skip CodeGraph entirely — indexing is the user's decision.

<!-- CODEGRAPH_END -->
