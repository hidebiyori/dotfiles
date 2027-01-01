# リポジトリ共通の設定と保守

言語やフレームワークに依存しない初期設定は、
[`src/project-presets/common/templates/`](../src/project-presets/common/templates/) で管理する。
各リポジトリへコピーして Git 管理し、CI と別の端末でも clone だけで使える状態にする。
セットアップや dotfiles の更新から、各プロジェクトへ自動反映しない。

## ドキュメントの管理

[文書の管理方針](documentation.md)に従い、READMEを入口、詳細文書を現在の構成・開発・運用の正本にする。
変更時は本文を更新し、完了した対応記録はGit・PRで参照する。新規作成・見直し用の雛形も同方針にまとめる。

## 新規アプリの構成

用途と実行・公開環境が近い既存アプリの構成を出発点にする。
実装言語、フレームワーク、ファイルの配置、開発コマンド、テスト、CI をリポジトリで確認する。
要件が共通する部分は既存構成を踏襲し、対応する共通プリセットがあれば利用する。
JavaScript / TypeScript の開発では、参考にしたアプリの言語やバージョンにかかわらず、
[TypeScript と Biome の共通ルール](../src/.codex/AGENTS.md#リポジトリ共通の構成ツール固定ブランチ保護)に従う。
公開先、認証、環境変数、データは新規アプリの要件に合わせて用意する。
Next.js では [Next.js プロジェクトの共通設定](project-presets.md) を参照する。
既存の Firebase プロジェクトにサイトを追加する場合は、
[共有 Firebase プロジェクトへのサイト追加](firebase-deploy-auth.md#共有-firebase-プロジェクトに-hosting-サイトを追加する) を参照する。

## 実行ファイルの配置

ディレクトリ名は実装言語ではなく、コマンドの使い方で決める。
`bin/` にシェルや Python のスクリプトを置いてよく、コンパイル済みである必要はない。

| 場所 | 用途 |
| --- | --- |
| `bin/` | 利用者が直接呼ぶ CLI、セットアップ・更新・共通保守の入口 |
| `scripts/` | アプリ内のビルド・検証・公開など、そのプロジェクトの開発作業 |
| `lib/` | 入口から読み込む共有処理 |

両方の用途がある場合に分ける。既存の構成を名前の統一だけのために移動しない。
dotfiles は `bin/` を入口、`lib/install/` を共有処理とし、
`src/bin/` はホームへ配置するコマンドの原本として使う。
アプリでは [共通プリセットの規約](project-presets.md#ディレクトリとコマンドの規約)に従い `scripts/` を基本にする。

## 外部サイトの取得と解析

自分が所有しないサイトから繰り返し情報を取得するときは、相手側の負荷を抑える。
大量取得だけでなく、少数のURLや手動で続けて行う取得・解析にも適用する。
まず手元のファイル・取得済みの結果を再利用し、公式API・利用条件・公開されたアクセス制限を優先する。

同じサイトへの取得は原則1件ずつ行い、応答本文の受信を終えてから `sleep` 等で待機する。
提供元の指定がなければ最低1秒を目安にし、応答が遅い場合や制限の兆候があれば間隔を広げる。
複数の処理を使う場合も接続先ごとに待機を共有し、それぞれの処理が個別に待つだけで同時取得しない。
再開時には記録済みの結果を使い、確認済みのページへ同じ取得を繰り返さない。

`429`・`503`・`Retry-After`が返されたら提供元の指定を守り、回数を限って待ち時間を増やす。
制限が続く場合やアクセス拒否・CAPTCHA・ログイン要求がある場合は、その制限を回避せず取得を止める。
未取得・未確認の範囲を記録し、取得成功と扱わない。
共通の行動規則は [外部サイトへのリクエスト](../src/.codex/AGENTS.md#外部サイトへのリクエストを配慮する)にまとめる。

## mise.lock の採用

`mise.toml` はツールの要求バージョンを指定し、`mise.lock` は解決した正確なバージョンと、
対応する backend が提供する取得 URL・チェックサムを記録する。
たとえば `node = "24"` だけでは、導入時期によってパッチバージョンが変わり得る。

| 対象 | 方針 |
| --- | --- |
| mise でビルド・テスト・公開用のツールを管理するプロジェクト | `mise.toml` と `mise.lock` を Git 管理することを基本にする |
| プロジェクト固有の mise ツールがない文書・ノート集 | `mise.toml` や `mise.lock` を形式だけのために追加しない |
| dotfiles のユーザー共通ツール | グローバル設定の指定範囲で更新する。プロジェクト用のルート `mise.lock` は不要 |
| `mise.local.toml` 等の端末固有設定 | 対応する local lockfile も含めて Git 管理しない |

完全なバージョンを `mise.toml` に書けばバージョン自体は固定できるが、
取得情報も記録する lockfile は再現性の確認に役立つ。
`mise.lock` は npm 等の依存関係を固定しないため、`package-lock.json` や `uv.lock` も維持する。

プロジェクトへ導入する場合は、次の順で差分を確認する。

```bash
mise lock
mise install --locked --jobs 1
```

`mise lock` はツールをインストールせずに lockfile を生成するが、解決のための通信は発生し得る。
lockfile をコミットし、CI も `--locked` で導入する。
CI と利用端末の各プラットフォームに必要な取得情報が含まれることを確認する。
`.mise/locks/` に依存グラフの付随ファイルが生成された場合は、それも対応する lockfile と管理する。
端末固有の lockfile に対応する付随ファイルは除外する。
URL に認証情報が含まれないことも、コミット前に確認する。
`--locked` でも未取得のツール等には通信が必要で、オフライン導入を保証するものではない。

更新時は `mise lock --bump node` のように対象を絞り、必要な導入・検証後にコミットする。
既存プロジェクトへは、CI と対応環境を確認しながら個別に導入する。
[mise の lockfile](https://mise.jdx.dev/dev-tools/mise-lock.html)。

## 既定ブランチの保護

`Your main branch isn't protected` は、既定ブランチに保護が設定されていないことを示す。
この警告や設定への案内が表示されることだけで、現在のプランで保護を利用できるとは判断しない。
先に対象の公開範囲・所有者のプランと、公式の利用条件・設定やAPIの応答を確認する。
従来のbranch protectionとブランチのrulesetはいずれも、GitHub Freeでは公開リポジトリが対象で、
非公開リポジトリにはPro / Team / Enterprise等の対応プランが必要。
[branch protectionの利用条件](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches)、
[rulesetの利用条件](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets)。
HTTP 403だけでプラン制約と断定せず、プラン変更を求める応答か、権限不足など別の理由かを確認する。

プラン非対応を確認した場合は保護設定を中止し、同じ設定要求を繰り返さない。
アプリ・ツール・dotfilesは、PRと対象コミットのCI成功を作業手順で確認し、既定ブランチのforce pushと削除を行わない。
文書・ノート集の手動編集を許す例外は維持する。個別の `AGENTS.md` に、GitHub上では強制できない制約と運用を記録し、
プランや公開範囲が変わった場合に利用可否を再確認する。

保護設定を利用できる場合は、日常の編集方法に応じて次のいずれかを選び、個別の `AGENTS.md` に用途と例外を記載する。

| 項目 | アプリ・ツール・dotfiles | 手動で直接編集する文書・ノート集 |
| --- | --- | --- |
| 利用者の main への通常 push | PR を経由する | 許可する |
| PR | 必須 | 利用者の手動編集には必須にしない |
| 必須 CI | PR で実行される検証ジョブを登録する | 直接 push を許すため必須チェックは設定しない。push 後の CI は実行できる |
| 承認レビュー | 個人運用では必須人数を 0 にする | 必須にしない |
| 既定ブランチの force push・削除 | 禁止 | 禁止 |

文書・ノート集では、Obsidian 等で手動で読み書きし、AI で分類・整理する運用を併用できる。
利用者の直接編集を許すことと、エージェントの通常作業を PR 経由にすることは両立する。
エージェントの直接 push も認める場合は、個別の指示で対象と条件を明記する。
直接 push 後の CI は事後検証なので、push 前の差分・リンク等の確認も行う。

新規の保護設定は Settings → Rules → Rulesets の branch ruleset を基本にし、
既定ブランチを対象に `Active` で適用する。
両方の運用で `Restrict deletions` と `Block force pushes` を有効にし、
管理者を含めて通常の bypass は設定しない。
直接編集する対象では `Restrict updates`、PR 必須、必須ステータスチェックを設定しない。

アプリ等では `Require a pull request before merging` と `Require status checks to pass before merging` を追加し、
対象ブランチを最新にする設定も有効にする。
必須チェックは、実際に PR で成功したジョブ名と提供元を確認して登録する。
文書だけの変更でも必須チェックが報告され、必要な検証が評価されるよう、workflow の条件等を確認する。
main へのマージ後にだけ実行する公開ジョブを、PR の必須チェックへ登録しない。
個人運用で承認者を確保できない場合も、承認人数 0 の PR と CI で運用できる。

ruleset と既存の branch protection は併せて適用され、厳しい方の条件が残る。
設定前に両方を確認し、既存の保護を不用意に置き換えない。
[設定できる保護ルール](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets)。

共通方針の文書化だけでは GitHub 側の設定は変わらない。
適用対象、既存ルール、プラン、PR の検証ジョブを確認してからリポジトリごとに設定し、
設定の保存後は実際に有効なルールを再確認する。

## GitHub の課金エラーで CI/CD が開始できない場合

対象コミットのチェックの注釈や Actions の実行記録で、支払いの問題や利用上限などの
課金エラーにより、必要なジョブが開始できなかったことを確認する。
待機中、原因不明、権限不足、開始後の失敗、[Artifact の保存失敗](#ストレージ上限で公開が止まったとき)には適用しない。

1. PR の先頭とマージ先のコミットを確認する。
   マージ予定の内容で、リポジトリの手順に従い、変更に必要なテストとビルドをローカルで実行する。
   対象が変わったら差分を確認し、影響する検証をやり直す。
2. 必要な検証がすべて通れば、通常の PR 操作でマージしてよい。
   未実施や失敗が残る場合、またはブランチ保護でマージできない場合は保留する。
   課金設定や保護ルールを変更しない。
3. マージ後の CI/CD も確認し、停止理由、対象コミット、ローカルの検証結果と公開状況を報告する。
   課金エラーでリリースが反映されなくてもよい。
   個別の手順でローカル配布した場合は、手渡した版と公開中の版を区別する。

復旧後は通常の必須 CI と公開手順に戻す。
[この例外を設ける理由](adr/0007-github-billing.md)も参照する。

### 課金エラー解消後に Cloud で公開を再開する

停止中は、対象の PR、マージ後のコミット SHA、実行へのリンクと未完了の工程を
Cloud から参照できる作業記録に残す。
手渡した版があれば、版番号と成果物の SHA-256 も記録する。
鍵やパスワードは記録しない。

再開時は最新の既定ブランチ、対象の変更を含むコミット、CI、公開先の実物を照合する。
月替わりだけで復旧を判断せず、必要なジョブの実行結果を確認する。

| 確認結果 | Cloud で再開する工程 |
| --- | --- |
| 対象の変更を含む版が公開済み | 公開後の検証と配布案内の未完了分だけを進める。古い公開処理は再実行しない |
| 公開が必要で、対象の変更が最新の既定ブランチにある | 最新の対象で必須 CI を確認し、既存の公開処理を使う。公開後にもう一度、配信中の版を照合する |
| 手渡した版の原本を Cloud から取得できない | 同じ版を作り直さず、個別の配布手順が許せば手渡し分の掲載を省き、より新しい版を既存の署名処理で配布する |
| 対象の変更が取り消された、公開先が不明、または途中の公開が残っている | 変更履歴、実行中の処理、タグや下書きを確認し、上書きや二重公開を防ぐ |

PC でしか扱えない鍵や原本が必要な場合は、
[その工程だけを PC に引き継ぐ](codex-cloud.md#例外の工程を-pc-に引き継ぐ)。

## CI の実行時間と検証範囲

CI の追加・見直し時や待ち時間が気になるときに、直近の複数の PR 実行を確認する。
完了までの時間、実行待ち、並列ジョブや各処理の所要時間を区別し、どこが待ち時間を決めているか調べる。
短時間で完了する場合は、判定や保守の複雑さも考慮して現状維持を選べる。
毎回すべてのリポジトリを計測する必要はない。

変更内容に応じた実行省略は、必要な検証と対象ファイルの関係が明確な場合に検討する。
共通処理、CI 自体、不明な変更では広く検証し、変更判定に失敗した場合も必要な検証を省略しない。
追加・削除・名前変更を含む差分、PR 全体と push の差分、取得件数の制限も確認する。
依存導入やキャッシュ、処理の重複の見直しも候補とし、検証の削減だけを前提にしない。

GitHub Actions では、必須チェックを持つ workflow 全体をパス条件で省略すると、チェックが保留となりマージを妨げる。
条件でスキップされたジョブは必須チェックを通過し得るため、必要なテストの成功とは区別する。
条件付き実行を導入する場合は、常に評価する必須チェックで変更判定と必要なジョブの結果を確認し、
判定失敗、必要なジョブの失敗・中止・予期しない省略を通過させない。
PR と main の実行条件を設計し、必要・不要・混在する変更や失敗・中止の場合を検証する。
設定後は ruleset の必須チェックと実際の PR の結果を確認する。
[GitHub の必須チェックのトラブルシューティング](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks)。

## GitHub Actions の依存ロック

GitHub Actions workflow lockfile は GitHub.com の Free、Team、Enterprise Cloud で利用できる。
`.github/workflows/actions.lock` は公式の [`gh-actions-lock`](https://github.com/github/gh-actions-lock)
拡張で生成し、手で編集しない。ロック済み workflow は直接参照した action と推移依存の記録済み commit を実行する。
[workflow dependency lockfile の仕様](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles)を参照する。

導入前に各 `uses:` が意図した現行版を参照していることを確認し、`gh actions-lock` を実行する。
生成時に workflow の参照がより具体的なタグへ書き換わることがあるため、workflow と lockfile の両方をレビューする。
Reusable workflow 呼び出し（`jobs.<job_id>.uses`）とコンテナ image は対象外で、別に commit SHA や image digest を確認する。
ローカル `./` action も自動では固定されないため、利用時は公式手順に沿って移行方法を選ぶ。

CI では `gh actions-lock --verify` を実行し、lockfile と workflow の不一致や参照元で検証できない pin を検出する。
公式の拡張をリリース版に固定し、GitHub API 読み取り用の `GH_TOKEN` には必要最小限の権限を与える。
workflow の追加や action 参照の追加・変更・削除後は再生成する。
Dependabot はロック済み workflow の action 更新 PR では対応する lockfile も更新するが、未導入 workflow は更新しない。
通常の Dependabot 更新 PR を停止している場合は、action の参照を変更するときに手動で再生成・検証する。

段階導入ではまず1リポジトリで lock と CI を確認し、依存更新時の再生成手順も確かめてから、各リポジトリの reusable workflow・ローカル action・コンテナ利用を調べて展開する。
lockfile は action の安全性を保証しないため、依存を更新する差分は通常の依存変更としてレビューする。

## JavaScript / TypeScript のテストランナー

プロジェクト間でテストの書き方と保守を揃えるため、Vitest を統一候補として優先的に評価する。
候補であり全プロジェクトへの採用は未決定。新規導入や既存テストの見直しでは、対象の Node・フレームワークとの
互換性、必要な機能、追加依存、CI の負荷と移行費用を確認し、各プロジェクトで採否を決める。
シンプルなテストに既存の `node:test` が適している場合は継続できる。統一だけを理由に一括移行しない。

移行時は既存のテスト対象と実行数を把握し、新旧の検出結果と CI の実行コマンドを照合する。
Jest からの移行では globals、モジュールのモック、タイマー、スナップショット、TypeScript のパス解決などの
差を確認し、期待する振る舞いを維持する。実行成功だけで失われたテストがないとは判断しない。
[Vitest の Jest 移行ガイド](https://vitest.dev/guide/migration/jest)を参照する。

画面テストでは DOM 環境や Testing Library 等の必要性を検討し、単体テストと実ブラウザ・統合テストの範囲を区別する。
Next.js の非同期 Server Components は Vitest の単体テストに制約があり、必要に応じて E2E を検討する。
[Next.js の Vitest ガイド](https://nextjs.org/docs/app/guides/testing/vitest)を参照する。
変更後は lockfile の依存経路と脆弱性、実行環境・CI の互換性も確認する。

## GitHub のメール保護と GH007

GitHub へ送るコミットでは、作成者とコミット者のメールアドレスが履歴に残る。
非公開を維持する場合は、[GitHub のメール設定](https://github.com/settings/emails)で
対象アカウントの `noreply` アドレスを確認する。
[コミット用メールアドレスの設定](https://docs.github.com/en/account-and-profile/how-tos/email-preferences/setting-your-commit-email-address)も参照する。

- 共通の Git 設定を読み込まない環境でも、コミット前に有効な設定を確認する。
  確認済みの値を `NOREPLY` に入れ、今回だけ指定する場合は
  `git -c user.email="$NOREPLY" commit` を使う。
  環境変数で上書きされる場合があるため、作成後も作成者とコミット者の両方を照合する。
  非公開アドレスはログや報告に出さない。
- `GH007` で push が拒否されたら、メール保護を有効にしたまま、
  リモートの反映状況と未送信のコミット範囲を確認する。
  設定の変更や追加コミットだけでは、親コミットに残るアドレスを取り除けない。

自分の未送信コミットが 1 件だけで、元のブランチを残す場合は次の手順を使う。

1. 作業ツリーとステージに別の変更がないことを確認する。
   元のコミットの親から新しい作業ブランチを作る。
2. `git cherry-pick --no-commit "$ORIGINAL"` で元の差分だけを適用する。
   `ORIGINAL` には元のコミット ID を指定する。
   ステージとメッセージを確認し、上記のアドレスを指定してコミットする。
3. `git diff --exit-code "$ORIGINAL" HEAD` で内容の一致を確認する。
   親とメールアドレスを再確認し、新しいブランチを通常の push で送る。
   PR と CI は新しいコミット ID で確認する。

複数のコミットや他者の変更が含まれる場合は、作成者と変更範囲を個別に確認する。
共有済みの履歴を書き換えたり、force push したりしない。

## 制限付き実行環境でのGit操作とNode検証

ソースファイルへの書き込みが許可されていても、実行環境によっては `.git` の書き込みが拒否される。ブランチ作成・ステージなどが `.git/...lock: Read-only file system` で失敗したら、まず作業ツリーと差分を確認し、同じ対象の操作だけを許可された実行文脈で再試行する。`.git` の権限変更や別経路での履歴書き換えは行わず、PR・CIの手順を維持する。

Next.jsのビルド・検証では、TypeScript CLIやテストランナーの子プロセス起動が `EPERM` で拒否されることがある。`Could not parse output from TypeScript's --showConfig` は、設定JSONの誤りとは限らず、子プロセスが起動できず出力が空だった場合にも表面化する。まず失敗したプロセスと実際の `EPERM` を確認し、必要なら型検査などの導入済みコマンドで切り分ける。制限が原因と確認できた場合は、依存の再導入・設定変更をせず、同じツールチェーンと検証コマンドを許可された実行文脈で再試行する。通常権限での失敗と昇格後の成功、CIの結果は別々に記録する。

Gitや検証コマンドの実行権限を一律に広げず、失敗原因を確認した上で、すでに許可された作業に必要な操作だけを再試行する。

## Codex Cloud からの公開確認

Codex Cloud では、環境の通信先制限により公開サイトを直接確認できないことがある。
まず[対象コミットの公開実行](#自動実行と公開結果の照合)を特定し、公開先と検証内容をワークフローで確認する。
GitHub Actions の場合は、対象リポジトリで実行 ID を `run_id` に指定して結果を読む。

~~~sh
gh run view "$run_id" --json headSha,event,status,conclusion,jobs \
  --jq '{headSha,event,status,conclusion,
         jobs:[.jobs[]? | {name,conclusion,steps:[.steps[]? | {name,conclusion}]}]}'
~~~

- 公開後に本番から取得した版や内容を期待値と照合し、必要な検査が成功していれば、
  実行へのリンクと確認した範囲を報告する。Cloud から同じ検査を繰り返す必要はない。
- 公開ジョブの成功だけでは本番への反映を判断できない。
  照合が省略された場合は未確認と伝え、失敗した場合はその内容を報告する。
  ログイン後の動作など、検査に含まれない項目は分けて扱う。
- 公開確認スクリプトは公開先に接続できる環境で実行する。
  通信失敗や版の不一致はエラーとして扱う。
  Cloud での接続制限を理由に、必須検査を省略したり終了コードを成功に変えたりしない。

### プロキシの拒否と公開先の応答を見分ける

直接確認が必要な場合は、[Cloud 環境の通信設定](https://learn.chatgpt.com/docs/environments/cloud-environments)で
対象ホストが許可されているか確認する。
プロキシ設定と TLS 検証を維持し、許可対象外なら接続を繰り返さない。
追加の許可が必要な場合は、対象ホストに絞って環境の管理者に相談する。

拒否された箇所が不明な場合は、認証情報を含まない公開 HTTPS URL を `public_url` に指定し、
[curl の出力項目](https://curl.se/docs/manpage.html#-w)で 1 回の通信を確認する。

~~~sh
curl --silent --show-error --fail --max-time 20 --output /dev/null \
  --write-out 'CONNECT=%{http_connect} HTTP=%{http_code}\n' -- "$public_url"
~~~

| 結果 | 判断 |
| --- | --- |
| `CONNECT=403 HTTP=000` | プロキシが接続を拒否し、公開先の HTTP 応答は取得できていない。公開先の権限変更や再公開の根拠にはしない |
| `CONNECT=200 HTTP=403` | 接続確立後に拒否された。配信経路や公開先のアクセス制御を調べる |
| `CONNECT=000 HTTP=403` | CONNECT の応答は記録されていない。HTTP の拒否だけではどこが拒否したか特定できない |
| `HTTP=000` だけが分かる | 応答を取得できていない。curl のエラーから TLS やタイムアウトなどの原因を切り分ける |
| `HTTP=200` | 応答を取得した。公開版の判定には別途、対象の版や内容の照合が必要 |

### 通信許可を棚卸しする

1. 各リポジトリの既定ブランチにあるセットアップ、ワークフロー、依存取得、公開・検証スクリプトを調べる。
   Cloud から実際にアクセスするホストと、その用途・根拠ファイルを記録する。
   変数の参照元と、必要な場合は確認できたリダイレクト先も調べる。
   文書の参考リンク、テスト用のホスト、CI や利用者のブラウザーからしか使わない通信先は追加対象にしない。
   公開済みの版を CI で照合済みなら、重複確認のためだけに許可を追加しない。
2. 環境ごとに[通信設定](https://learn.chatgpt.com/docs/environments/cloud-environments)を読み、
   無制限のインターネットアクセスを無効、パッケージ管理用ドメインの許可を有効にする。
   その環境で実際に有効なプリセットと既存の個別許可を確認し、未許可で必要性を説明できるホストだけを個別に追加する。
   プリセットの内容は固定リストで推測せず、用途や許可状況を確認できないものは保留する。
   既存の個別許可を削除せず、広いワイルドカードも追加しない。
3. 環境設定を保存し、必要なら再公開する。新しいタスクで有効な設定を読み直し、追加先への必要最小限の通信を確認する。
   上の[プロキシ拒否の切り分け](#プロキシの拒否と公開先の応答を見分ける)を使い、制限や TLS 検証は回避しない。
   申請・承認・保存・公開と、新しいタスクでの反映確認は別々に扱う。
   非公開リポジトリの名前、固有のホストや公開先、認証情報は公開文書に記録しない。

## GitHub Actions の成果物とストレージ

Artifact の保持期間は、用途とダウンロード元を確認して `actions/upload-artifact` ごとに
`retention-days` で指定する。同一実行内の一時的な受け渡しは3日程度、テスト・デバッグ用は
7日程度を目安とし、公開・復旧に必要な成果物は利用期間に合わせて設定する。使わない成果物は
アップロードをやめる。日数は目安であり、後続ワークフロー、再実行、手動ダウンロードの期限を優先する。
設定は新規 Artifact に適用され、既存のものには遡及しない。

公開済み資産の復元やバックアップに使う Artifact は、次の実行までの間隔や失敗時の復旧も考慮する。
保持期限を短くして全世代が失効すると、次の公開に支障が出る場合がある。削除時は一覧・作成日時・
サイズ・用途・依存関係を確認し、現用や復旧に必要なものと用途不明のものを保護する。
リポジトリ全体の保持期間はチェック結果、ワークフロー実行履歴やログにも影響するため、
Artifact だけを減らす目的で安易に短縮しない。

部分再実行後の成果物の出自を Actions API で確認すると、実行されなかった過去のジョブが後の実行回にも表示される場合がある。`run_attempt` やジョブ数だけで別のアップロードと判断せず、作成・完了時刻とアップロード手順を照合する。出自を一意に確認できなければ削除せず保留する。

復旧用成果物に複数世代の静的資産が入る場合は、内容ハッシュが同じファイルを一度だけ格納してから
まとめて圧縮する方式を比較する。ファイルの内容とパスを同じ入力でそろえ、圧縮後の Artifact の容量と
復元後の全パス・ハッシュを確認して採否を決める。

形式を切り替える場合は名前で新旧を判別し、旧形式の読み取りと最新の確定済み復旧元を維持する。
復元時は新形式を優先し、同じ形式では元の作成日時と出自で選ぶ。過去のワークフローの再実行で
旧形式の成果物が作られても、この優先順位で復元元を選ぶ。圧縮する側の変更を分けておくと、
切り戻し後も新形式から復元できる。マージ後は公開結果と保全済みの復旧元を読み戻して確認する。

Actions の Artifact と GitHub Packages はストレージ枠を共有し、Actions Cache は別枠で管理される。
ストレージは月内の使用量を時間積算するため、削除後も当月の積算は戻らない。
現在の保存量と請求画面の使用量、実行分数を区別して確認する。Cache は未アクセス期間や容量に応じて
GitHub が削除する。設定や上限の詳細は [Actions の料金](https://docs.github.com/en/billing/concepts/product-billing/github-actions)、
[Cache の制限と削除](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching#usage-limits-and-eviction-policy)、
[保持期間の設定](https://docs.github.com/en/actions/tutorials/store-and-share-data#configuring-a-custom-artifact-retention-period)を参照する。

### 旧版の静的ファイルを引き継ぐ公開

公開をまたいで開き続けるタブは、起動時の HTML が指す JS・CSS などを後から取得する。
旧版を一定期間使えるようにするサイトでは、必要な旧ファイルの URL と内容を、新しい公開版にも含める。
利用者の端末で画面一式を保存する方式は、アプリの更新手順とオフライン要件に合わせて検証する。
[公開後の更新と復帰](web-app-candidates.md#優先して確認する候補)・[オフライン対応の検討事項](web-app-offline.md)を参照する。

1. 現在の配信版と復元元を確認する。
   保存先を移す場合は、必要な旧形式の復元と、移行先からの読み戻しを先に試す。
   既存 Artifact の整理は、対応する復旧元と、元の実行を再実行するときの参照先を確認した分から行う。
2. 保持が必要な旧ファイルを復元して新版に同梱し、その出力を検証する。
   同じジョブで検証済みの出力を公開できる構成では、ジョブ間の受け渡し用 Artifact を省ける。
   Release と公開先への書き込みに使う認証は、既定ブランチの公開処理に限定する。
3. Release を復旧元にする場合は、次回に引き継ぐ公開静的ファイルを公開前に直接保存する。
   コミット・実行 ID・ファイルのパス・SHA-256 を記録し、読み戻して照合する。
   形式と対象世代を一意に選べるようにし、必要な世代の保持条件と添付ファイルの上限を確認する。
   [Release の容量制限](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases#storage-and-bandwidth-quotas)を参照する。
4. 公開直前に対象コミットと検証済み出力を再確認し、同じ出力を公開する。
   公開を確認したあとに確定分を保存する。
   結果が不明な場合は、公開前に保存した分と直前の確定分を復旧に使える状態に保つ。
5. 本番で対象の版を確認し、公開前に記録した旧ファイルの URL・内容のハッシュ・必要な応答ヘッダーを照合する。
   次のビルドで選ぶ復元元を確認する。
   Artifact 依存を外す変更では、公開実行で新規 Artifact が作られていないことも確認する。

世代切り替えの確認は、該当する既存テストを再利用し、不足するケースを公開方式の変更と合わせて補う。
同じ確認を行う npm の入口は `test:release-transition`、実行ファイルは `scripts/check-release-transition.<拡張子>` に揃える。
入口の関数を置く場合は `checkReleaseTransition` とする。
複数の機能を確認するテストでは、各機能の入口も使えるようにする。

| 画面を引き継ぐ方式 | テストで確認する動作 |
| --- | --- |
| 配信先が旧ファイルも提供する | 旧版を開いたまま新版の配信に切り替える。旧版の遅延読み込みや画面遷移が成功し、新しく開いた画面で新版を使えることを確認する |
| Service Worker が画面一式を保持する | 新版の準備に失敗しても旧版を使えること、準備完了後に切り替えられることを確認する。オフライン起動を提供する場合は、切り替え前後の再起動も確認する |

#### 自動実行と公開結果の照合

PR の検証とマージ後の公開は、対象コミットの実行 ID・起動イベント・ジョブ結果を照合する。
実行が見つからないときは、PR の head または既定ブランチの対象 SHA、イベント条件、認証方式を確認する。
時間を置いて、同じ対象を再照合する。
[ワークフローの起動条件](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows)・[GITHUB_TOKEN で発生するイベント](https://docs.github.com/en/actions/concepts/security/github_token#when-github_token-triggers-workflow-runs)を参照する。

~~~sh
gh run list --workflow "$workflow_file" --commit "$expected_sha" \
  --json databaseId,event,status,conclusion,headSha
~~~

実行を確認できたら、ID を指定して待機、開始、公開ステップと確認ステップの結果を追う。
手動実行が必要なときは、先に対象コミットと同じ公開先に待機中・実行中の処理がないことを確かめる。
同一の同時実行グループでは、既定で後続の起動が待機中の実行を置き換えることがある。
手動実行の結果も、対象 SHA、PR の必須チェック、本番の版と照合する。
[同時実行の制御](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)を参照する。

### ストレージ上限で公開が止まったとき

ジョブのログやチェックの注釈で、Artifact の保存がストレージ上限で止まったか確認する。
警告メールや使用量の見積もりだけでは切り替えない。
必須 CI が止まった場合はマージを保留する。
配布だけが止まった場合は、PR と必須 CI を通常どおり進める。
上限が続く間は同じ公開の再実行を繰り返さず、対象の実行結果と本番への影響を報告する。

依頼の完了条件は、各プロジェクトで変更を利用できる経路に照らして判断する。

- 文書の更新や、既存のアプリにデータを追加する作業など、公開 workflow を待たずに成果を確認できる場合は、必要な検証・マージ・データ反映まで進めて完了とする。本番データを更新した場合は読み戻して確認する。
- 配布物の作成と受け渡しに、Artifact を使わない検証済みの手順があれば、その手順で進める。
  PC が必要な場合は[該当工程だけを引き継ぐ](codex-cloud.md#例外の工程を-pc-に引き継ぐ)。
  対象コミット、配布した版と取得先を照合し、手渡しと本番公開を区別する。
- 新しい公開が必要で、利用できる別の経路がなければ、本番反映を保留する。
  検証・マージまでの結果と未完了の範囲を報告する。

上限の解消後は、配布済みの版と保留中の変更を照合する。
まだ必要な公開だけを通常の経路で行い、本番を確認する。
個別プロジェクトの運用文書には、独立した反映経路と完了の確認方法を記載する。

## 改行・編集設定

導入済みの Python 3 で、変更予定を確認してから反映する。

```bash
python3 ~/git/dotfiles/bin/init-project-config.py /path/to/repository
python3 ~/git/dotfiles/bin/init-project-config.py /path/to/repository --write
```

通常実行はプレビューのみ。`--write` は存在しない `.editorconfig` と `.gitattributes` だけを作成する。
既存ファイルと手動配置のリンクは維持し、内容の統合は差分を見て個別に行う。
親ディレクトリがリンクの場合や、設定ファイルの場所にディレクトリがある場合は停止する。
コマンドはネットワーク通信、依存導入、Git 操作を行わない。
Windows ネイティブで Python が導入済みなら `python3` の代わりに `py -3` を使える。

- `.editorconfig`: UTF-8、LF、最終改行、スペース2個。Python は4個、Makefile はタブ、
  Markdown は末尾スペースを維持する。
- `.gitattributes`: テキストは LF、`.bat` / `.cmd` は作業ツリーで CRLF とする。
  EditorConfig も同じ拡張子の例外を指定する。バイナリは Git の自動判定で変換を避ける。

既存のファイルを一括整形・再正規化する処理は含めない。
既存リポジトリへの導入では `git diff` と `git ls-files --eol` で影響を確認し、
意図した改行変更だけをコミットする。文字コード変換は別途判断する。
[Git のファイル属性](https://git-scm.com/docs/gitattributes)。

これらは初期テンプレートで、作成後は各リポジトリの設定として管理する。
原本の更新時は必要な差分を比較して取り込み、プロジェクト固有の例外を維持する。
Next.js の初期化でも同じ原本を使う。
[Next.js の共通設定](project-presets.md)を参照する。

## 依存更新

GitHub Actions だけを使うリポジトリ:

```bash
python3 ~/git/dotfiles/bin/init-project-config.py /path/to/repository --github-actions
python3 ~/git/dotfiles/bin/init-project-config.py /path/to/repository --github-actions --write
```

Node / npm のアプリでは次の `--node` を使う。npm と GitHub Actions の設定を用意する。
新規の `.npmrc` には `min-release-age=3` を設定する。
どちらの雛形も `open-pull-requests-limit: 0` とし、通常更新 PR は作らない。
脆弱性はアラートで確認し、修正を手動で行う。
セキュリティ更新 PR も停止するには、次の GitHub 側の設定を別途実施する。
将来バージョン更新 PR を使う場合は、各リポジトリで上限を変更する。
雛形のスケジュールは月曜の週次、minor / patch はグループ化、major は別 PR としてある。
[Dependabot の設定](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference)。

`.github/dependabot.yml` / `.github/dependabot.yaml` が既にあれば維持する。
対象ディレクトリがルート以外の場合や、他のパッケージ管理方式を使う場合は、
既存設定と雛形を比較して対象・更新頻度・例外を各リポジトリで調整する。
dotfiles 自身には GitHub Actions 用の設定を導入している。

## GitHub 側の Dependabot 設定

通常のバージョン更新 PR は `.github/dependabot.yml` の
`open-pull-requests-limit: 0` で停止できる。
セキュリティ更新 PR はこの上限に含まれず、GitHub 側の設定で停止する。
脆弱性の通知を受ける Dependabot alerts は有効に保ち、修正は手動で確認する。

GitHub CLI (`gh`) で認証済みの環境から、対象を明示して実行する。

```bash
python3 ~/git/dotfiles/bin/configure-dependabot.py OWNER/REPO
python3 ~/git/dotfiles/bin/configure-dependabot.py OWNER/REPO --write
```

通常実行でも API で現在の状態を読み取るが、設定は変更しない。
`--write` は管理権限を確認した対象1件の Dependabot security updates を無効にし、
Dependabot alerts を有効にして、反映後の両方の状態を再確認する。
設定済みなら変更リクエストは送らない。対象は github.com の `OWNER/REPO` に限定し、
URL・Git remote・全リポジトリ一覧から対象を推測しない。
fine-grained token を使う場合はリポジトリの Administration の書き込み権限が必要。
通信は1件ずつ、応答後に最低1秒空け、権限不足・アクセス制限時は再試行せず停止する。
変更直後に旧状態が返る場合だけ、読み取りを最大3回まで行って反映を待つ。
変更リクエスト自体は繰り返さない。
途中で失敗した場合、設定を自動で巻き戻さず、原因を確認して同じコマンドを再実行する。

使用する公式 API は
[security updates の確認・停止](https://docs.github.com/en/rest/repos/repos#disable-dependabot-security-updates)と
[alerts の確認・有効化](https://docs.github.com/en/rest/repos/repos#enable-vulnerability-alerts)。
依存ファイル・workflow・既存 PR のクローズ・Watch・メール通知設定は変更しない。
PR を作る auto-triage rules も変更しないので、存在する場合は次の項目で確認する。

## 依存関係と実行環境のセキュリティ確認

Dependabotとパッケージ管理ツールの監査は対象範囲・集計単位が異なるため、件数だけで同じ結果と判断しない。
主要フレームワークの公式セキュリティ告知も照合し、lockfileに含まれないNode.js等の実行環境は別に確認する。
ローカルの有効な版、プロジェクトの固定値、CI・公開時の導入設定を区別し、必要な箇所を揃える。

依存更新は対象を絞り、既存キャッシュを優先する。
キャッシュのメタデータが古いと、更新コマンドが成功しても修正版に届かない場合がある。
更新後の依存ツリーと修正範囲を照合し、届かないパッケージの情報だけを再取得する。
コマンドの終了コードや変更件数だけで修正済みとは扱わない。

期限付き例外は、再評価時に公式告知の撤回状態も確認する。
撤回はパッケージのコード修正とは区別して記録し、撤回済みの告知を期限だけを理由に再オープンしない。
新しい告知への監査は継続する。
公式情報は[Node.jsのセキュリティ情報](https://nodejs.org/en/security/)と
[GitHubのglobal advisory API](https://docs.github.com/en/rest/security-advisories/global-advisories)を参照する。

### 新しい依存パッケージの待機期間

新しく依存を解決するときは、公開から3日以上経過したパッケージを選ぶ。
端末全体の既定値に加え、npm / uv を使うプロジェクトにも設定をコミットする。
対応版は npm 11.10.0 以降、相対期間に対応した uv、pip 26.1 以降。
ツールが未導入なら設定を先に用意できるが、動作確認済みとは扱わない。

| ツール | ユーザー設定の原本 / 配置先 (Linux) | プロジェクト設定 |
| --- | --- | --- |
| npm | [`src/.npmrc`](../src/.npmrc) → `~/.npmrc` | `.npmrc` に `min-release-age=3` |
| uv | [`src/.config/uv/uv.toml`](../src/.config/uv/uv.toml) → `~/.config/uv/uv.toml` | `uv.toml` に `exclude-newer = "3 days"`、または `pyproject.toml` の `[tool.uv]` に同じキー |
| pip | [`src/.config/pip/pip.conf`](../src/.config/pip/pip.conf) → `~/.config/pip/pip.conf` | プロジェクト単位の自動読込はない。必要な導入コマンドに `--uploaded-prior-to=P3D` を指定 |

pip の設定は `[global]` セクションの `uploaded-prior-to = P3D`。
Linux の設定再適用では、配置先がない場合だけこれらをリンクする。
既存ファイルや手動リンクは認証・独自レジストリを含む可能性があるため維持し、値を表示せずに対象キーだけ個別に統合する。
Windows ネイティブでは `~/.npmrc`、`%APPDATA%\uv\uv.toml`、`%APPDATA%\pip\pip.ini` に同じ内容を設定する。
macOS の pip は `~/Library/Application Support/pip/pip.conf` 等、利用版の設定探索先も確認する。
XDG・環境変数・CLI オプションで配置先や値を変更している場合は、実際の読み込み先を確認する。

```bash
python3 ~/git/dotfiles/bin/init-project-config.py /path/to/app --node --write
python3 ~/git/dotfiles/bin/init-project-config.py /path/to/python-project --python --write
```

通常実行はプレビューのみ。既存の `.npmrc` / `uv.toml` は維持する。
`pyproject.toml` がある場合、`--python` は `uv.toml` を作成しない。
別の `uv.toml` を作ると既存の `[tool.uv]` が読まれなくなるため、既存ファイルへ手動で統合する。
uv のトップレベル設定は `uv pip` にも適用されるが、`[pip]` の個別指定があればそちらが優先される。

待機設定は新しい候補の選択に使う。既存の lockfile を安全性の検査結果として扱わず、
`npm ci` や `uv sync --frozen` 等による固定済み依存の導入まで一律に拒否すると考えない。
lockfile は維持し、設定確認のために依存を再インストールしない。
npm は `npm config get min-release-age` が `3` であることを確認する。
一部の版ではこの値が内部で `before` に変換されて `null` になるため、
その場合は `npm config get before` の日時が実行時刻のおよそ3日前か確認する。
pip は `python -m pip config get global.uploaded-prior-to` で対象キーだけ確認する。

待機期間はセキュリティ修正版の採用も遅らせるため、脆弱性の確認は継続する。
緊急の修正は対象と理由を確認し、そのコマンドだけ npm の `--min-release-age=0`、
uv の `--exclude-newer=false`、pip の `--uploaded-prior-to=P0D` で解除できる。
恒久的な除外や lockfile の更新を自動で行わず、修正版の内容と適用結果を確認する。

仕様は [npm の設定](https://docs.npmjs.com/cli/v11/using-npm/config#min-release-age)、
[uv の設定](https://docs.astral.sh/uv/reference/settings/#exclude-newer)と
[配置・優先順位](https://docs.astral.sh/uv/concepts/configuration-files/)、
[pip のアップロード日時フィルター](https://pip.pypa.io/en/stable/user_guide/#filtering-by-upload-time)を参照する。

## 新規リポジトリ作成時のチェックリスト

Codex で開発を始めるときは、[Cloud の準備と確認](codex-cloud.md#リポジトリごとの移行手順)を行う。
PC で実行する場合は[プロジェクト登録と初回スレッド](codex.md#codex-のプロジェクト登録と初回スレッド)を参照する。

- [ ] [初期設定](#改行編集設定)を導入し、用途に応じて Node CI などを選ぶ。
- [ ] [ツールの固定方針](#miselock-の採用)を選び、採用時は lockfile と CI の `--locked` を揃える。
- [ ] npm / uv / pip を使う場合は、対応版と[3日間の待機設定](#新しい依存パッケージの待機期間)を確認する。
- [ ] Settings → General の Features で Projects を無効にし、Pull Requests の Automatically delete head branches を有効にする。作成後に実際の設定を確認する。
- [ ] [既定ブランチの保護](#既定ブランチの保護)の利用可否を先に確認し、利用できる場合は保護を設定する。利用できない制約と代わりの運用、直接編集の要件は個別の `AGENTS.md` に明記する。
- [ ] 自動 PR を停止するリポジトリでは、Dependabot の全エコシステムの
  `open-pull-requests-limit` を `0` にする。既存設定は初期化コマンドで上書きされないため個別に確認する。
- [ ] `configure-dependabot.py OWNER/REPO --write` を実行し、
  `security updates=disabled, alerts=enabled` の確認結果を得る。
- [ ] Settings → Advanced Security → Dependabot rules に、
  PR を作成する auto-triage rule があれば無効にする。
  組織が強制するルールは組織管理者へ確認する。
- [ ] Dependency graph が有効であることを確認する。
  API を利用できない場合は同じ画面で Dependabot alerts を有効、security updates を無効にする。
- [ ] メールで受ける場合は Watch → Custom → Security alerts を購読し、
  個人の通知設定で Dependabot alerts の Email を有効にする。
- [ ] 差分・必要な検証・CI を確認して、設定をコミットする。

auto-triage rules と通知設定は、このコマンドでは確認・変更できない項目として画面で確認する。
[PR 作成ルールと security updates の関係](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/manage-your-dependency-security/auto-triage-dependabot-alerts)。

個人アカウントの Settings → Code security では、新規リポジトリ向けの既定値も設定できる。
Dependabot security updates の自動有効化を不要なら一度見直し、alerts は有効に保つ。
このアカウント全体の設定はコマンドの対象外とし、作成後は上のコマンドで実際の状態を確認する。
[アカウント単位の新規リポジトリ設定](https://docs.github.com/en/account-and-profile/how-tos/account-settings/managing-security-and-analysis-features#enabling-or-disabling-features-for-new-repositories)。

## Node / npm の CI

```bash
python3 ~/git/dotfiles/bin/init-project-config.py /path/to/app --node
python3 ~/git/dotfiles/bin/init-project-config.py /path/to/app --node --write
```

`--node` は、基本設定と Dependabot に加え、存在しない `mise.toml` と CI の雛形を追加する。
読み取り可能な `package.json` と `package-lock.json` が必要。
新しく CI を作る場合は `check` / `test:ci` / `build` の npm scripts と、
TypeScript を依存に持つ場合は `typecheck` も先に用意する。
必要な設定が足りなければ、基本設定も書き込まずに停止する。

既存の `mise.toml` / `.mise.toml` は維持する。Node の指定が含まれることを確認する。
新規テンプレートは Node 24 系を指定し、
[mise の公式 Action](https://github.com/jdx/mise-action)でプロジェクトの設定から導入する。
CI の共通雛形は `actions/checkout@v7`、`jdx/mise-action@v5`、`actions/cache@v6` を使う。
mise 本体は公開後24時間以上経過した安定リリースから選び、
`minimum_release_age: 24h` でこの待機時間を明示する。Node 等のツールの更新時期は別に管理する。
ツールの導入は1並列、npm はダウンロードキャッシュを利用する。
初期化コマンドは `mise.lock` を生成しない。lockfile を採用するときは
[導入手順](#miselock-の採用)に従い、mise Action の `install_args` を `--locked --jobs 1` に変更する。
依存導入後に lockfile が変わっていないことを確認してから、
`check` → 任意の `typecheck` → `test:ci` → `build` を順番に実行する。
CI の権限は `contents: read`、実行時間は20分までとし、同じ ref の古い検証は取り消す。

`.github/workflows/` に既存の YAML があれば、追加の検証 workflow は作成しない。
[`node-check.yml`](../src/project-presets/common/templates/node-check.yml)と比較し、既存 CI に必要な部分を統合する。
既定ブランチが `main` 以外の場合や、ビルド用の環境変数・生成処理が必要な場合も個別に調整する。
npm の lifecycle scripts は既定で無効にする。依存パッケージのビルドが必要なら、
対象を確認して `npm rebuild <package>` 等をプロジェクトの手順へ追加する。

このコマンド自体は依存導入や CI の実行を行わない。
各リポジトリで差分と検証結果を確認し、コミット・PR に含める。
公開ジョブと認証は各プロジェクトで管理する。
同じ検証処理を複数リポジトリで維持する負担が増えた段階で、再利用可能な workflow への切り出しを判断する。

## テンプレートの手動更新

自動更新 PR を使わず、公式の安定リリースと移行手順を確認して更新する。

1. Action の実行ランタイム・Runner の要件・入力や既定値の変更を確認する。
   アプリ用 Node のバージョンと、Action 自身の実行ランタイムは分けて確認する。
2. 共通雛形を更新し、YAML と入力の互換性、初期設定コマンドの既存テストを検証する。
   Node の系統を変更する場合は LTS とアプリの対応状況も確認する。
3. 導入済みリポジトリの workflow に必要な差分を取り込む。
   既存のキャッシュ設定、公開条件、認証、プロジェクト固有の処理を維持する。
4. リポジトリごとに検証してコミットし、PR の CI を確認してマージする。
   公開が起動する場合は本番確認まで追う。

初期化コマンドは既存ファイルを上書きせず、プリセットの横断チェックも CI 雛形を検査しない。
原本の更新だけでは導入済み workflow に反映されないため、コピー先を別途確認する。

## 共通プリセットの横断チェック

Next.js の共通プリセットを導入したリポジトリを、指定した順に確認する。

```bash
python3 ~/git/dotfiles/bin/check-project-presets.py /path/to/app-one /path/to/app-two
```

対象一覧を繰り返し使う場合は、端末ローカルの
`~/.config/dotfiles/projects.json` 等にパス文字列の JSON 配列を置く。
実際のプロジェクト名やパスを dotfiles の公開ファイルへ追加しない。

```json
[
  "~/git/app-one",
  "~/git/app-two"
]
```

```bash
python3 ~/git/dotfiles/bin/check-project-presets.py --projects-file ~/.config/dotfiles/projects.json
```

一覧内の相対パスは一覧ファイルのディレクトリが基準となる。
引数のパスと一覧ファイルは併用でき、同じディレクトリは1回だけ確認する。
自動探索、ネットワーク通信、同期、依存導入、Git 操作は行わない。
出力は対象の末尾のディレクトリ名と状態に限定し、絶対パスや設定内容は転送しない。

終了コードは全件同期済みが `0`、未同期ありが `1`、確認できない対象ありが `2`。
エラーがあっても残りの対象を確認し、エラーは未同期より優先して終了コードに反映する。
対象ごとに既存の `sync-project-presets.py --check` を呼び出すため、
検査範囲は共通プリセット2個と管理情報の一致まで。
初期テンプレートやルート設定の継承、npm scripts、アプリの動作は別途確認する。
個別のエラー詳細は対象に対して単体の `--check` を実行して確認する。

## Markdown の相対リンク検証

```bash
python3 ~/git/dotfiles/bin/check-markdown-links.py /path/to/repository
```

Git 管理されている `*.md` / `*.markdown` を作業ツリーの内容で確認する。
通常のインラインリンク、画像、1行の参照定義を使うリンクに対応し、
相対参照先のファイル・ディレクトリの存在を検査する。
日本語、URL エンコード、括弧を含む参照先も扱う。
参照先の欠落とリポジトリ外への相対リンクは問題として報告する。
対応する参照定義がない括弧の並びは、Markdown と同じく通常の文章として扱う。

fenced code、インラインコード、HTML コメント内の例は除外する。
外部 URL、絶対パス、見出しアンカーの存在、HTML / Wiki 独自のリンク構文は検証しない。
Markdown 全体の構文検証ではないため、インデントによるコードブロックや複数行の参照定義等を使う場合は、
その形式に対応する検証をプロジェクト側で選ぶ。
Markdown 自体がシンボリックリンクのものは読み込まず、除外件数を表示する。

通信や書き換えは行わない。問題は参照元の相対パスと行番号で報告し、
リンク先の値やクエリは出力しない。
終了コードは問題なしが `0`、リンクの問題ありが `1`、読み取り等の確認エラーありが `2`。
新しい文書は `git add` 後に対象へ含まれる。
dotfiles の Linux CI でもこのコマンドを実行する。
