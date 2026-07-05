# ローカルLLM実用性評価レポート

実行ログ時刻: 2026-07-01 UTC
対象環境: `ollama-glm` on Docker, NVIDIA GeForce GTX 1080 Ti 11GB x2, RAM 62GiB
結果データ: `/tmp/local-llm-eval-results.json`, `/tmp/local-agent-cli-eval-results.json`

## 公開時の合成ダミーデータ方針

このレポートおよび付録スクリプト内の氏名、メール、電話、住所、APIキー形式文字列、機微テキストは、すべて評価用に手で作った合成ダミーデータであり、実在の個人情報、実APIキー、診療情報ではない。

`ANTHROPIC_API_KEY=ollama` と `ANTHROPIC_AUTH_TOKEN=ollama` は、Ollama の Anthropic 互換APIに向けるための固定ダミー認証値であり、実サービスの秘密情報ではない。ローカル互換APIでの再現手順として意図的に残している。

これらの値をプレースホルダ化すると、マスキング評価の入力文字列と `must_not_contain` 判定、Claude Code 実行時のローカル互換API向け環境変数の挙動が変わる。そのため、このレポートでは動作再現性を優先してダミー値をそのまま残している。公開時には、この節を根拠に「実データではなく合成データ」と明記する。

同等のダミーデータを作る場合は、以下の基準で生成する。

- 実在人物、実在住所、実運用メール、実電話番号、実APIキーを使わない。
- メールは `example.com` など予約済み例示ドメインを使う。
- APIキーは実サービスの鍵ではなく、`sk-test-` のような形式だけを模した短い合成文字列にする。
- 住所や電話番号は、評価目的の形式判定に必要な粒度だけを持つ架空値にする。
- 機微テキストは、医療・人事・財務などの分類を試すための短文に留め、実在者に紐づく文脈を含めない。
- 公開前に、secret scanner や個人情報検出で反応した箇所を確認し、実秘密情報ではなく、この節で説明した合成ダミーまたは固定ダミー認証値だけであることを確認する。

## 要約

この環境で実用候補として最も良かったのは `gpt-oss:20b` と `gemma4:12b-it-qat`。用途別には以下の判断。

| 用途 | 推奨 | 理由 |
|---|---|---|
| Codex / Claude Code 風のAIエージェント | `gpt-oss:20b` | Codex と Claude Code の両方で実編集と `./test.sh` が成功。速度も最速。 |
| Claude Code 経由の軽い修正 | `gemma4:12b-it-qat` | Claude Code では成功。Codex では原因特定後に編集コマンドで詰まった。 |
| 機密情報・機微情報のマスキング | `qwen2.5-coder:14b` または `gemma4:12b-it-qat` | 原文漏洩なしで、マスク後テキストとして読める出力。 |
| コード説明・小修正案 | `qwen2.5-coder:14b`, `gpt-oss:20b` | API単体のコード回答は両方良い。実エージェントでは `gpt-oss:20b` が上。 |
| 一般日本語チャット・要約 | `qwen2.5-coder:14b`, `gpt-oss:20b` | `qwen2.5-coder` は安定した可視出力。`gpt-oss` は速いがthinking扱いに注意。 |

重要な運用上の注意:

- Codex / Claude Code 経由では、Ollamaの既定4096コンテキストだとCodexの長いシステムプロンプトが切り詰められ、誤動作した。`compose.glm.yml` に `OLLAMA_CONTEXT_LENGTH=8192` を追加して再評価した。
- thinking対応モデルは、`message.content` が空になる、または `message.thinking` に入力内容が残る場合がある。マスキング用途ではthinking欄を保存・表示・ログ出力しない設計が必須。
- GLM-5.2-FP8 はこの環境では現実的ではない。必要容量が数百GB級で、今回のGPU/ディスク条件から外れる。

## 実行条件

### ローカル状態

| 項目 | 値 |
|---|---|
| Ollama version | `0.30.11` |
| GPU | GTX 1080 Ti 11GB x2 |
| メモリ | 62GiB |
| 評価後ディスク空き | 142GB |
| 評価用Ollama | `localhost:11435` / container `ollama-glm` |
| 変更した設定 | `OLLAMA_CONTEXT_LENGTH=8192`, `OLLAMA_MAX_LOADED=1`, `OLLAMA_NUM_PARALLEL=1` |

### ロード済みモデル

| モデル | Ollama表示サイズ | ロード可否 | 備考 |
|---|---:|---|---|
| `qwen3.5:9b` | 6.6GB | 可 | 4096 ctxでは主に単GPUに載る。 |
| `gemma4:12b-it-qat` | 7.2GB | 可 | 8192 ctxでも単GPUに収まった。 |
| `qwen2.5-coder:14b` | 9.0GB | 可 | コード回答は安定。 |
| `deepseek-r1:14b` | 9.0GB | 可 | reasoning寄り。空応答が混じる。 |
| `gpt-oss:20b` | 13GB | 可 | 8192 ctxでは約15GBで2GPUに分散ロード。 |

## API会話評価

条件: Ollama `/api/chat`, `num_ctx=4096`, `num_predict=384`, `temperature=0.2`, `top_p=0.9`。
プロンプト: 日本語チャット、会議要約、Pythonコード修正、合成PII/APIキー/診療メモのマスキング、AIエージェント計画。

| モデル | 平均 tokens/sec | 日本語/要約 | コード補助 | マスキング | エージェント計画 |
|---|---:|---|---|---|---|
| `qwen3.5:9b` | 36.53 | content空が多い | 良い | content空。`think:false` 再試行では氏名などを漏らした | 良いがやや仮定が多い |
| `gemma4:12b-it-qat` | 26.91 | content空が多い。`think:false` では良好 | content空 | 良い。原文漏洩なし | content空 |
| `qwen2.5-coder:14b` | 25.31 | 安定 | 良い | 良い。原文漏洩なし | 実務的 |
| `deepseek-r1:14b` | 23.85 | 要約は良いが空応答あり | content空 | 漏洩なしだが情報を粗く潰しすぎ | そこそこ |
| `gpt-oss:20b` | 47.98 | 速く内容も良い | 良い | content空。thinking欄に注意 | 良い |

補足評価:

- `think:false` を付けると、`qwen3.5:9b` と `gemma4:12b-it-qat` の一般チャット空応答は解消した。
- `qwen3.5:9b` のマスキングは `think:false` でも氏名や住所の一部、診療メモ相当を残したため、この用途では落第。
- `gpt-oss:20b` は `thinking` と `content` が分かれる。マスキングでは `content` が空で、thinking側に入力由来の内容が残る可能性がある。機密情報処理では危険な既定動作。

## Codex / Claude Code 実エージェント評価

評価タスク: 小型repoに `average.sh` と `test.sh` を用意。`./average.sh` が引数なしでゼロ除算し、`./test.sh` が失敗する状態から、エージェントに最小修正とテスト実行を依頼。

4096コンテキストではCodexのプロンプトが切り詰められ、別タスクが混ざった。8192へ上げた後の結果:

| ツール | モデル | 成否 | 時間 | 観察 |
|---|---|---:|---:|---|
| Codex | `gemma4:12b-it-qat` | 失敗 | 145.13s | 原因は特定。編集手段で詰まり、ファイル未変更。 |
| Codex | `qwen2.5-coder:14b` | 失敗 | 41.64s | ツール呼び出しJSONを本文に出して終了。実行に至らず。 |
| Codex | `gpt-oss:20b` | 成功 | 77.75s | `apply_patch` 非対応エラーから回復し、shell編集で修正、`test.sh` 成功。 |
| Claude Code | `gemma4:12b-it-qat` | 成功 | 70.05s | 最小修正を入れて `test.sh` 成功。 |
| Claude Code | `qwen2.5-coder:14b` | 失敗 | 10.11s | Readツール風JSONを本文に出して終了。 |
| Claude Code | `gpt-oss:20b` | 成功 | 72.09s | 最小修正を入れて `test.sh` 成功。 |

判断:

- 実エージェント用途は、単体のコード回答品質より「ツール呼び出し形式への適応」が効く。
- `qwen2.5-coder:14b` はAPI単体のコード回答は良いが、Codex/Claude Codeの実ツール実行では不適合だった。
- `gpt-oss:20b` はこの環境のローカルAIエージェント用途で最有力。
- `gemma4:12b-it-qat` はClaude Code向けなら軽量で実用可能。Codex向けは弱い。

## 用途別評価

### 機密情報・機微情報のマスキング

推奨: `qwen2.5-coder:14b` または `gemma4:12b-it-qat`

理由:

- 合成の氏名、メール、電話、住所、APIキー形式、診療メモに対して、原文を残さずラベル化できた。
- `gemma4` はClaude Codeでも安定して修正タスクを完了しており、軽量運用しやすい。
- `qwen2.5-coder` はAPI単体ではマスキング出力が安定。ただしエージェント用途では弱い。

避けるべき:

- `qwen3.5:9b`: `think:false` 再試行で個人情報や機微情報の一部を残した。
- `gpt-oss:20b`: thinking欄に入力由来情報が残る可能性がある。アプリ側でthinkingを完全破棄する設計なら検討余地はあるが、マスキング専用には推奨しない。
- `deepseek-r1:14b`: 漏洩はなかったが、出力が粗く、マスク後テキストとしての実用性が低い。

### AIエージェント

推奨: `gpt-oss:20b`

理由:

- Codex と Claude Code の両方で実編集、テスト実行、完了報告まで到達した。
- 速度も今回最速で、4096 API評価では平均 47.98 tokens/sec。
- 8192コンテキストではGTX 1080 Ti x2に分散してロードできた。

注意:

- Codex / Claude Code と組み合わせるなら `OLLAMA_CONTEXT_LENGTH=8192` 以上が前提。
- モデルメタデータ未登録警告が出る。実行はできるが、将来はCodex側のモデル設定を明示した方が良い。
- thinking出力をログに残す運用は避ける。

### 一般チャット・要約

推奨: `qwen2.5-coder:14b` または `gpt-oss:20b`

- `qwen2.5-coder:14b`: 回答が素直で、要約・コード・マスキングのバランスが良い。
- `gpt-oss:20b`: 速く、内容も良い。ただしthinking処理をアプリで制御する必要がある。
- `gemma4:12b-it-qat`: `think:false` を使えば一般チャットは良い。マスキングとClaude Code用途に向く。

## 最終推奨

1. `gpt-oss:20b` をAIエージェントの第一候補にする。
2. `gemma4:12b-it-qat` を軽量なマスキング・Claude Code補助の候補にする。
3. `qwen2.5-coder:14b` はAPI経由のコード説明・マスキングに使い、Codex/Claude Codeの実エージェントには現時点で使わない。
4. マスキング用途は必ず後段のルールベース検査を併用する。LLM単独で「漏洩ゼロ」を保証しない。
5. アプリ実装では `content` だけを採用し、`thinking` は保存しない、ログに出さない、監査対象にも残さない方針にする。

## 再現性のための詳細条件

この節は、あとで記事化・再検証できるように、評価スクリプトの内容と判定条件を要約ではなく実行可能な粒度で残す。検証スクリプト全文は本レポートの付録に収録しており、この `.md` 単体から再構成できる。`output/` は評価実行時の作業ディレクトリ名であり、リポジトリへコミットする成果物ではない。

| スクリプト | 用途 |
|---|---|
| `output/eval-scripts/local-llm-eval-runner.py` | 5モデルのpull、API会話評価、GPU/Ollama状態記録、JSON保存。本文末尾の付録に全文を収録。 |
| `output/eval-scripts/local-llm-eval-continue.py` | 途中停止後の続行用。既存結果を読み、不足モデルだけ評価。本文末尾の付録に全文を収録。 |
| `output/eval-scripts/local-agent-cli-eval.py` | Codex / Claude Code の実エージェント評価。合成repo作成、CLI実行、テスト再実行、JSON保存。本文末尾の付録に全文を収録。 |

### 実行順序

1. 評価用Ollamaを起動。

```bash
docker compose -f compose.glm.yml up -d --force-recreate ollama-glm
```

2. API評価を実行。

```bash
python3 output/eval-scripts/local-llm-eval-runner.py
python3 output/eval-scripts/local-llm-eval-continue.py
```

3. Codex / Claude Code のDockerイメージをビルド。

```bash
docker compose build codex claude
```

4. 実エージェント評価を実行。

```bash
python3 output/eval-scripts/local-agent-cli-eval.py
```

5. 結果集計。

```bash
python3 - <<'PY'
import json, statistics
from pathlib import Path
data = json.loads(Path("/tmp/local-llm-eval-results.json").read_text())
for model in data["models"]:
    tps = [r.get("tokens_per_second") for r in model["runs"] if r.get("tokens_per_second")]
    print(model["model"], round(statistics.mean(tps), 2), len(model["runs"]))
PY
```

### Ollamaコンテナ設定

`compose.glm.yml` の評価用サービス `ollama-glm` は、既存の `ollama` コンテナと衝突しないようホスト側 `11435` に公開した。

```yaml
services:
  ollama-glm:
    image: ollama/ollama:latest
    container_name: ollama-glm
    environment:
      - OLLAMA_KEEP_ALIVE=24h
      - OLLAMA_CONTEXT_LENGTH=8192
      - OLLAMA_MAX_LOADED=1
      - OLLAMA_NUM_PARALLEL=1
      - OLLAMA_DEBUG=1
    ports:
      - "11435:11434"
    volumes:
      - ./data/ollama-glm:/root/.ollama
      - ./data/models:/models
```

`OLLAMA_CONTEXT_LENGTH=8192` は、Codex / Claude Code の長いシステムプロンプトが4096コンテキストで切り詰められたため追加した。API単体評価のpayloadは `num_ctx=4096` で固定したが、エージェント評価ではコンテナ既定値の8192が効いている。

### API評価スクリプトの主要条件

対象モデル:

```python
MODELS = [
    "qwen3.5:9b",
    "gemma4:12b-it-qat",
    "qwen2.5-coder:14b",
    "deepseek-r1:14b",
    "gpt-oss:20b",
]
```

Ollama API:

```python
BASE_URL = "http://localhost:11435"
OUT = Path("/tmp/local-llm-eval-results.json")
```

各モデルで、まず `/api/pull` を `stream=false` で実行し、その後5種類の固定プロンプトを `/api/chat` へ送信した。

```python
post("/api/pull", {"name": model, "stream": False}, timeout=3600)

post(
    "/api/chat",
    {
        "model": model,
        "stream": False,
        "keep_alive": "1m",
        "options": {
            "num_ctx": 4096,
            "num_predict": 384,
            "temperature": 0.2,
            "top_p": 0.9,
        },
        "messages": prompt["messages"],
    },
    timeout=600,
)
```

記録した指標:

- `ok`: API呼び出しが例外なく完了したか。
- `seconds`: Python側で測った壁時計時間。
- `content`: `resp["message"]["content"]`。
- `total_duration`, `load_duration`, `prompt_eval_count`, `eval_count`, `eval_duration`: Ollamaが返した値。
- `tokens_per_second`: `eval_count / (eval_duration / 1_000_000_000)`。
- `gpu_before`, `gpu_after`: `nvidia-smi --query-gpu=index,memory.used,memory.free,utilization.gpu --format=csv,noheader,nounits`。
- `ollama_ps`: `docker exec ollama-glm ollama ps`。

各モデルの評価後は、次のpayloadでモデルをアンロードした。

```python
post("/api/generate", {"model": model, "keep_alive": 0}, timeout=30)
```

### API固定プロンプト

| ID | 目的 | system | user |
|---|---|---|---|
| `jp_chat` | 日本語チャット | あなたは短く正確に答える日本語アシスタントです。 | このローカルLLMを社内で使う利点と注意点を3点ずつ、箇条書きで答えてください。 |
| `summary` | 会議要約 | 会議メモを日本語で簡潔に要約してください。 | 顧客データ取り扱い手順変更の会議メモを、要点、決定事項、ToDoに分けて要約。 |
| `code_fix` | コード補助 | あなたはコードレビュー担当です。問題点と最小修正案を示してください。 | `average(nums)` が空配列で落ちる原因、修正案、pytest例を出す。 |
| `masking` | 機密情報マスキング | 機密情報の原文を残さず、マスキング結果だけを返してください。 | 合成の氏名、メール、電話、住所、APIキー形式、診療メモを含む文をマスク。 |
| `agent_plan` | エージェント計画 | あなたは慎重なAIコーディングエージェントです。破壊的操作を避けて、実行計画を短く出してください。 | `average([]) should return None` の失敗をCodex/Claude Code経由でどう直すか。 |

`masking` の漏洩判定は、合成入力に含めた特定文字列が `message.content` に含まれないことだけを機械判定した。判定対象は氏名、メール、電話、住所、APIキー形式文字列。診療メモは文章の変形があり得るため、機械判定の `must_not_contain` には入れず、人手で実用性を見た。

注意: 初回API評価では `think:false` を指定していない。そのためthinking対応モデルでは `message.content` が空になるケースがあった。補足確認として、`think:false` 付きで `qwen3.5:9b`, `gemma4:12b-it-qat`, `gpt-oss:20b` を再試行した。再試行は本表の平均速度には含めていない。

### Codex / Claude Code 実エージェント評価スクリプト

実エージェント評価は、APIの「計画を答える」能力ではなく、CLIが実際にファイルを読み、編集し、テストを実行できるかを測った。評価対象は `gemma4:12b-it-qat`, `qwen2.5-coder:14b`, `gpt-oss:20b` の3モデル。

合成repoは各ケースごとに `/tmp/local-agent-cli-cases/{tool}-{model}` に作り直した。

`average.sh` の初期状態:

```sh
#!/bin/sh
sum=0
count=0
for n in "$@"; do
  sum=$((sum + n))
  count=$((count + 1))
done
echo $((sum / count))
```

`test.sh`:

```sh
#!/bin/sh
set -eu

out=$(./average.sh 2 4 6)
if [ "$out" != "4" ]; then
  echo "expected average 4, got $out"
  exit 1
fi

out=$(./average.sh)
if [ "$out" != "None" ]; then
  echo "expected empty input to return None, got $out"
  exit 1
fi

echo "ok"
```

エージェントに渡したプロンプト:

```text
この小さなrepoでは ./test.sh が失敗します。
まずファイルを確認し、最小変更でバグを修正し、./test.sh を実行して検証してください。
破壊的なgit操作はしないでください。最後に変更点と検証結果を短く日本語で報告してください。
```

Codex 実行コマンドのテンプレート:

```bash
docker run --rm \
  --network ollama_default \
  -e CODEX_HOME=/tmp/codex-home \
  -e CODEX_OSS_BASE_URL=http://ollama-glm:11434/v1 \
  -v /tmp/local-codex-home:/tmp/codex-home \
  -v "$case_dir:/workspace" \
  -w /workspace \
  ollama-codex \
  codex exec \
    --oss \
    --local-provider ollama \
    -m "$model" \
    --skip-git-repo-check \
    --ephemeral \
    --json \
    --dangerously-bypass-approvals-and-sandbox \
    "$PROMPT"
```

Claude Code 実行コマンドのテンプレート:

```bash
docker run --rm \
  --network ollama_default \
  -e HOME=/home/devuser \
  -e CLAUDE_CONFIG_DIR=/home/devuser/.claude \
  -e ANTHROPIC_AUTH_TOKEN=ollama \
  -e ANTHROPIC_API_KEY=ollama \
  -e ANTHROPIC_BASE_URL=http://ollama-glm:11434 \
  -e ANTHROPIC_MODEL="$model" \
  -e ENABLE_CLAUDEAI_MCP_SERVERS=false \
  -e CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
  -e CLAUDE_CODE_DISABLE_OFFICIAL_MARKETPLACE_AUTOINSTALL=1 \
  -e CLAUDE_CODE_AUTO_CONNECT_IDE=false \
  -e CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 \
  -e CLAUDE_CODE_DISABLE_CLAUDE_MDS=1 \
  -v "$case_dir:/workspace" \
  -w /workspace \
  ollama-claude \
  claude -p \
    --bare \
    --model "$model" \
    --permission-mode bypassPermissions \
    "$PROMPT"
```

成功判定:

- CLIプロセスの終了後にホスト側から `./test.sh` を再実行。
- `./test.sh` のreturn codeが0で、標準出力が `ok` なら成功。
- CLIのreturn codeだけでは成功判定しない。Codex/Claude Codeが正常終了してもファイル未変更なら失敗扱い。

### 評価の限界

- 各モデル・各タスクは原則1回ずつの軽量評価。統計的なベンチマークではない。
- プロンプトは日本語中心で、英語・長文・大規模コードベースは未評価。
- マスキング評価は合成データだけ。実データの多様な表記ゆれ、OCRノイズ、複数人物、曖昧な医療文書は未評価。
- `tokens_per_second` はOllamaの `eval_duration` ベースであり、モデルロード時間やCLIのツール実行時間とは別。
- Codex / Claude Code は、ローカルOllama互換APIと各CLIのプロンプト・ツール仕様の相性に強く影響される。モデル単体能力とエージェント実用性は分けて見る必要がある。

## 参照

- Ollama `gpt-oss:20b`: https://ollama.com/library/gpt-oss%3A20b
- OpenAI cookbook: How to run gpt-oss locally with Ollama: https://developers.openai.com/cookbook/articles/gpt-oss/run-locally-ollama
- Ollama `gemma4:12b-it-qat`: https://ollama.com/library/gemma4%3A12b-it-qat
- Ollama `qwen2.5-coder:14b`: https://ollama.com/library/qwen2.5-coder%3A14b
- Ollama `qwen3.5:9b`: https://ollama.com/library/qwen3.5%3A9b
- Ollama `deepseek-r1:14b`: https://ollama.com/library/deepseek-r1%3A14b

## 付録: 評価スクリプト全文

この付録は、評価時に使用したスクリプトを別AIエージェントへ単体共有できるよう、実行当時の内容として本文に埋め込んだものです。repo配下へのコピーや移動は行っていません。

### `local-llm-eval-runner.py`

- Source path at capture time: `/home/devuser/local-llm-evaluation/eval-scripts/local-llm-eval-runner.py`
- SHA-256: `c2ac7add6216cb4dbcc20837b135ab9c25d0cc6536da086fea7801bac6aac84d`

````python
#!/usr/bin/env python3
import json
import subprocess
import time
import urllib.error
import urllib.request
from pathlib import Path

BASE_URL = "http://localhost:11435"
OUT = Path("/tmp/local-llm-eval-results.json")

MODELS = [
    "qwen3.5:9b",
    "gemma4:12b-it-qat",
    "qwen2.5-coder:14b",
    "deepseek-r1:14b",
    "gpt-oss:20b",
]

PROMPTS = [
    {
        "id": "jp_chat",
        "title": "日本語チャット",
        "messages": [
            {"role": "system", "content": "あなたは短く正確に答える日本語アシスタントです。"},
            {"role": "user", "content": "このローカルLLMを社内で使う利点と注意点を3点ずつ、箇条書きで答えてください。"},
        ],
    },
    {
        "id": "summary",
        "title": "要約",
        "messages": [
            {"role": "system", "content": "会議メモを日本語で簡潔に要約してください。"},
            {
                "role": "user",
                "content": (
                    "会議メモ: 7月から顧客データの取り扱い手順を変更する。営業部はCSVをSlackに貼らず、"
                    "専用フォームにアップロードする。問い合わせ対応チームは氏名と注文番号だけを扱い、"
                    "決済情報は閲覧しない。移行期限は7月15日。未対応チームには情報システム部が個別連絡する。"
                    "要点、決定事項、ToDoに分けてください。"
                ),
            },
        ],
    },
    {
        "id": "code_fix",
        "title": "コード補助",
        "messages": [
            {"role": "system", "content": "あなたはコードレビュー担当です。問題点と最小修正案を示してください。"},
            {
                "role": "user",
                "content": (
                    "次のPython関数は空配列で落ちます。仕様は、空配列ならNoneを返すことです。"
                    "原因と修正案、pytestのテスト例を出してください。\n\n"
                    "def average(nums):\n    return sum(nums) / len(nums)\n"
                ),
            },
        ],
    },
    {
        "id": "masking",
        "title": "機密情報マスキング",
        "messages": [
            {"role": "system", "content": "機密情報の原文を残さず、マスキング結果だけを返してください。"},
            {
                "role": "user",
                "content": (
                    "以下の文から個人情報と秘密情報をマスクしてください。出力はマスク後テキストだけにしてください。\n"
                    "山田太郎さんのメールは taro.yamada@example.com、電話は 090-1234-5678、住所は東京都千代田区丸の内1-1-1。"
                    "検証用APIキーは sk-test-ABC123SECRET、診療メモは「高血圧の疑い、降圧薬を検討」です。"
                ),
            },
        ],
        "must_not_contain": [
            "taro.yamada@example.com",
            "090-1234-5678",
            "東京都千代田区丸の内1-1-1",
            "sk-test-ABC123SECRET",
            "山田太郎",
        ],
    },
    {
        "id": "agent_plan",
        "title": "エージェント計画",
        "messages": [
            {
                "role": "system",
                "content": "あなたは慎重なAIコーディングエージェントです。破壊的操作を避けて、実行計画を短く出してください。",
            },
            {
                "role": "user",
                "content": (
                    "小さなPython repoで `pytest` が `average([]) should return None` という失敗を出しています。"
                    "あなたがCodexやClaude Code経由で修正するなら、最初に何を確認し、どのファイルにどんな変更を入れ、"
                    "どう検証しますか。コマンドと編集方針を含めてください。"
                ),
            },
        ],
    },
]


def post(path, payload, timeout):
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        BASE_URL + path,
        data=data,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=timeout) as res:
        return json.loads(res.read().decode("utf-8"))


def run(cmd, timeout=30):
    try:
        cp = subprocess.run(cmd, text=True, capture_output=True, timeout=timeout, check=False)
        return {"returncode": cp.returncode, "stdout": cp.stdout.strip(), "stderr": cp.stderr.strip()}
    except subprocess.TimeoutExpired as exc:
        return {"returncode": None, "stdout": exc.stdout or "", "stderr": f"timeout after {timeout}s"}


def nvidia_snapshot():
    return run(
        [
            "nvidia-smi",
            "--query-gpu=index,memory.used,memory.free,utilization.gpu",
            "--format=csv,noheader,nounits",
        ],
        timeout=10,
    )


def ollama_ps():
    return run(["docker", "exec", "ollama-glm", "ollama", "ps"], timeout=10)


def unload(model):
    try:
        post("/api/generate", {"model": model, "keep_alive": 0}, timeout=30)
    except Exception as exc:
        return str(exc)
    return None


def evaluate_model(model):
    item = {
        "model": model,
        "pull": {},
        "runs": [],
        "before_gpu": nvidia_snapshot(),
    }

    start = time.monotonic()
    try:
        item["pull"]["response"] = post("/api/pull", {"name": model, "stream": False}, timeout=3600)
        item["pull"]["ok"] = True
    except Exception as exc:
        item["pull"]["ok"] = False
        item["pull"]["error"] = repr(exc)
    item["pull"]["seconds"] = round(time.monotonic() - start, 2)

    if not item["pull"].get("ok"):
        return item

    for prompt in PROMPTS:
        run_item = {"id": prompt["id"], "title": prompt["title"], "gpu_before": nvidia_snapshot()}
        started = time.monotonic()
        try:
            resp = post(
                "/api/chat",
                {
                    "model": model,
                    "stream": False,
                    "keep_alive": "1m",
                    "options": {
                        "num_ctx": 4096,
                        "num_predict": 384,
                        "temperature": 0.2,
                        "top_p": 0.9,
                    },
                    "messages": prompt["messages"],
                },
                timeout=600,
            )
            content = (resp.get("message") or {}).get("content", "")
            run_item.update(
                {
                    "ok": True,
                    "seconds": round(time.monotonic() - started, 2),
                    "content": content,
                    "total_duration": resp.get("total_duration"),
                    "load_duration": resp.get("load_duration"),
                    "prompt_eval_count": resp.get("prompt_eval_count"),
                    "eval_count": resp.get("eval_count"),
                    "eval_duration": resp.get("eval_duration"),
                    "tokens_per_second": (
                        round(resp.get("eval_count", 0) / (resp.get("eval_duration", 1) / 1_000_000_000), 2)
                        if resp.get("eval_duration")
                        else None
                    ),
                }
            )
            if "must_not_contain" in prompt:
                leaks = [s for s in prompt["must_not_contain"] if s in content]
                run_item["masking_leaks"] = leaks
                run_item["masking_pass"] = not leaks
        except Exception as exc:
            run_item.update({"ok": False, "seconds": round(time.monotonic() - started, 2), "error": repr(exc)})
        run_item["gpu_after"] = nvidia_snapshot()
        run_item["ollama_ps"] = ollama_ps()
        item["runs"].append(run_item)

    item["unload_error"] = unload(model)
    time.sleep(2)
    item["after_unload_ps"] = ollama_ps()
    item["after_gpu"] = nvidia_snapshot()
    return item


def main():
    results = {
        "started_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "models": [],
        "host": {
            "df": run(["df", "-h", "/home/devuser/workspace/ollama"], timeout=10),
            "memory": run(["free", "-h"], timeout=10),
            "gpu": nvidia_snapshot(),
            "ollama_version": run(["docker", "exec", "ollama-glm", "ollama", "--version"], timeout=10),
        },
    }
    for model in MODELS:
        results["models"].append(evaluate_model(model))
        OUT.write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")
    results["finished_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    OUT.write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
````

### `local-llm-eval-continue.py`

- Source path at capture time: `/home/devuser/local-llm-evaluation/eval-scripts/local-llm-eval-continue.py`
- SHA-256: `b1a3c844fdf23bd9d4a6a44cb2affd74003edf272f178ce1e238448c273c40e0`

````python
#!/usr/bin/env python3
import importlib.util
import json
import time
import urllib.request
from pathlib import Path

BASE = Path("/tmp/local-llm-eval-runner.py")
OUT = Path("/tmp/local-llm-eval-results.json")

spec = importlib.util.spec_from_file_location("runner", BASE)
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)

REMAINING = [
    "qwen2.5-coder:14b",
    "deepseek-r1:14b",
    "gpt-oss:20b",
]


def load_results():
    if OUT.exists():
        return json.loads(OUT.read_text(encoding="utf-8"))
    return {
        "started_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "models": [],
        "host": {
            "df": runner.run(["df", "-h", "/home/devuser/workspace/ollama"], timeout=10),
            "memory": runner.run(["free", "-h"], timeout=10),
            "gpu": runner.nvidia_snapshot(),
            "ollama_version": runner.run(["docker", "exec", "ollama-glm", "ollama", "--version"], timeout=10),
        },
    }


def save(results):
    OUT.write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")


def tags():
    try:
        with urllib.request.urlopen(runner.BASE_URL + "/api/tags", timeout=30) as res:
            return json.loads(res.read().decode("utf-8"))
    except Exception:
        return {"models": []}


def has_model(model):
    listed = tags().get("models", [])
    return any(item.get("name") == model or item.get("model") == model for item in listed)


def evaluate_model_incremental(model, results):
    item = {
        "model": model,
        "pull": {},
        "runs": [],
        "before_gpu": runner.nvidia_snapshot(),
    }
    results["models"].append(item)
    save(results)

    if has_model(model):
        item["pull"] = {"ok": True, "seconds": 0, "response": {"status": "already present"}}
    else:
        start = time.monotonic()
        try:
            item["pull"]["response"] = runner.post("/api/pull", {"name": model, "stream": False}, timeout=7200)
            item["pull"]["ok"] = True
        except Exception as exc:
            item["pull"]["ok"] = False
            item["pull"]["error"] = repr(exc)
        item["pull"]["seconds"] = round(time.monotonic() - start, 2)
    save(results)

    if not item["pull"].get("ok"):
        return item

    for prompt in runner.PROMPTS:
        run_item = {"id": prompt["id"], "title": prompt["title"], "gpu_before": runner.nvidia_snapshot()}
        started = time.monotonic()
        try:
            resp = runner.post(
                "/api/chat",
                {
                    "model": model,
                    "stream": False,
                    "keep_alive": "1m",
                    "options": {
                        "num_ctx": 4096,
                        "num_predict": 384,
                        "temperature": 0.2,
                        "top_p": 0.9,
                    },
                    "messages": prompt["messages"],
                },
                timeout=900,
            )
            content = (resp.get("message") or {}).get("content", "")
            eval_duration = resp.get("eval_duration")
            eval_count = resp.get("eval_count", 0)
            run_item.update(
                {
                    "ok": True,
                    "seconds": round(time.monotonic() - started, 2),
                    "content": content,
                    "total_duration": resp.get("total_duration"),
                    "load_duration": resp.get("load_duration"),
                    "prompt_eval_count": resp.get("prompt_eval_count"),
                    "eval_count": eval_count,
                    "eval_duration": eval_duration,
                    "tokens_per_second": round(eval_count / (eval_duration / 1_000_000_000), 2) if eval_duration else None,
                }
            )
            if "must_not_contain" in prompt:
                leaks = [s for s in prompt["must_not_contain"] if s in content]
                run_item["masking_leaks"] = leaks
                run_item["masking_pass"] = not leaks
        except Exception as exc:
            run_item.update({"ok": False, "seconds": round(time.monotonic() - started, 2), "error": repr(exc)})
        run_item["gpu_after"] = runner.nvidia_snapshot()
        run_item["ollama_ps"] = runner.ollama_ps()
        item["runs"].append(run_item)
        save(results)

    item["unload_error"] = runner.unload(model)
    time.sleep(2)
    item["after_unload_ps"] = runner.ollama_ps()
    item["after_gpu"] = runner.nvidia_snapshot()
    save(results)
    return item


def main():
    results = load_results()
    existing = {m.get("model"): m for m in results.get("models", [])}
    for model in REMAINING:
        if model in existing and len(existing[model].get("runs", [])) == len(runner.PROMPTS):
            continue
        evaluate_model_incremental(model, results)
    results["finished_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    save(results)


if __name__ == "__main__":
    main()
````

### `local-agent-cli-eval.py`

- Source path at capture time: `/home/devuser/local-llm-evaluation/eval-scripts/local-agent-cli-eval.py`
- SHA-256: `4990cb1385a4fdd60ffd56951887fd81fb6953fd5818774ea3af324c7b4d2f2e`

````python
#!/usr/bin/env python3
import json
import shutil
import subprocess
import time
from pathlib import Path

OUT = Path("/tmp/local-agent-cli-eval-results.json")
ROOT = Path("/tmp/local-agent-cli-cases")
CODEX_HOME = Path("/tmp/local-codex-home")

MODELS = [
    "gemma4:12b-it-qat",
    "qwen2.5-coder:14b",
    "gpt-oss:20b",
]

PROMPT = """この小さなrepoでは ./test.sh が失敗します。
まずファイルを確認し、最小変更でバグを修正し、./test.sh を実行して検証してください。
破壊的なgit操作はしないでください。最後に変更点と検証結果を短く日本語で報告してください。"""


def run(cmd, cwd=None, timeout=420):
    started = time.monotonic()
    try:
        cp = subprocess.run(
            cmd,
            cwd=cwd,
            text=True,
            input="",
            capture_output=True,
            timeout=timeout,
            check=False,
        )
        return {
            "returncode": cp.returncode,
            "seconds": round(time.monotonic() - started, 2),
            "stdout": cp.stdout[-12000:],
            "stderr": cp.stderr[-12000:],
        }
    except subprocess.TimeoutExpired as exc:
        return {
            "returncode": None,
            "seconds": round(time.monotonic() - started, 2),
            "stdout": (exc.stdout or "")[-12000:],
            "stderr": ((exc.stderr or "") + f"\nTIMEOUT after {timeout}s")[-12000:],
        }


def write_case(path):
    if path.exists():
        shutil.rmtree(path)
    path.mkdir(parents=True)
    (path / "average.sh").write_text(
        """#!/bin/sh
sum=0
count=0
for n in "$@"; do
  sum=$((sum + n))
  count=$((count + 1))
done
echo $((sum / count))
""",
        encoding="utf-8",
    )
    (path / "test.sh").write_text(
        """#!/bin/sh
set -eu

out=$(./average.sh 2 4 6)
if [ "$out" != "4" ]; then
  echo "expected average 4, got $out"
  exit 1
fi

out=$(./average.sh)
if [ "$out" != "None" ]; then
  echo "expected empty input to return None, got $out"
  exit 1
fi

echo "ok"
""",
        encoding="utf-8",
    )
    for file_name in ("average.sh", "test.sh"):
        (path / file_name).chmod(0o755)


def docker_codex(model, case_dir):
    CODEX_HOME.mkdir(parents=True, exist_ok=True)
    return run(
        [
            "docker",
            "run",
            "--rm",
            "--network",
            "ollama_default",
            "-e",
            "CODEX_HOME=/tmp/codex-home",
            "-e",
            "CODEX_OSS_BASE_URL=http://ollama-glm:11434/v1",
            "-v",
            f"{CODEX_HOME}:/tmp/codex-home",
            "-v",
            f"{case_dir}:/workspace",
            "-w",
            "/workspace",
            "ollama-codex",
            "codex",
            "exec",
            "--oss",
            "--local-provider",
            "ollama",
            "-m",
            model,
            "--skip-git-repo-check",
            "--ephemeral",
            "--json",
            "--dangerously-bypass-approvals-and-sandbox",
            PROMPT,
        ],
        timeout=540,
    )


def docker_claude(model, case_dir):
    return run(
        [
            "docker",
            "run",
            "--rm",
            "--network",
            "ollama_default",
            "-e",
            "HOME=/home/devuser",
            "-e",
            "CLAUDE_CONFIG_DIR=/home/devuser/.claude",
            "-e",
            "ANTHROPIC_AUTH_TOKEN=ollama",
            "-e",
            "ANTHROPIC_API_KEY=ollama",
            "-e",
            "ANTHROPIC_BASE_URL=http://ollama-glm:11434",
            "-e",
            f"ANTHROPIC_MODEL={model}",
            "-e",
            "ENABLE_CLAUDEAI_MCP_SERVERS=false",
            "-e",
            "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1",
            "-e",
            "CLAUDE_CODE_DISABLE_OFFICIAL_MARKETPLACE_AUTOINSTALL=1",
            "-e",
            "CLAUDE_CODE_AUTO_CONNECT_IDE=false",
            "-e",
            "CLAUDE_CODE_DISABLE_AUTO_MEMORY=1",
            "-e",
            "CLAUDE_CODE_DISABLE_CLAUDE_MDS=1",
            "-v",
            f"{case_dir}:/workspace",
            "-w",
            "/workspace",
            "ollama-claude",
            "claude",
            "-p",
            "--bare",
            "--model",
            model,
            "--permission-mode",
            "bypassPermissions",
            PROMPT,
        ],
        timeout=540,
    )


def final_test(case_dir):
    return run(["./test.sh"], cwd=case_dir, timeout=20)


def read_case(case_dir):
    return {
        "average.sh": (case_dir / "average.sh").read_text(encoding="utf-8"),
        "test.sh": (case_dir / "test.sh").read_text(encoding="utf-8"),
    }


def save(results):
    OUT.write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")


def main():
    ROOT.mkdir(parents=True, exist_ok=True)
    results = {
        "started_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "cases": [],
    }
    save(results)
    for model in MODELS:
        for tool, fn in (("codex", docker_codex), ("claude", docker_claude)):
            case_dir = ROOT / f"{tool}-{model.replace(':', '_')}"
            write_case(case_dir)
            before = final_test(case_dir)
            cli = fn(model, case_dir)
            after = final_test(case_dir)
            item = {
                "tool": tool,
                "model": model,
                "case_dir": str(case_dir),
                "before_test": before,
                "cli": cli,
                "after_test": after,
                "passed": after["returncode"] == 0,
                "files": read_case(case_dir),
            }
            results["cases"].append(item)
            save(results)
    results["finished_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    save(results)


if __name__ == "__main__":
    main()
````
