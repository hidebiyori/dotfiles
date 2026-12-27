# Codex の共通指示とスキル

日常の実行先は [Codex Cloud](codex-cloud.md) とする。
リポジトリごとの移行、定期タスクの切り替え、PC が必要な工程の引き継ぎは同文書を参照する。

## 情報を置く場所

| 場所 | 管理する内容 |
| --- | --- |
| `src/.codex/AGENTS.md` | 全プロジェクトに共通する行動規則と、必要時に読む手順への参照 |
| [`docs/learnings.md`](learnings.md) | 会話・検証から得た共通知見の採用条件、公開前確認、短い判断基準と参照先 |
| dotfiles の `docs/` | 複数プロジェクトで再利用する操作・調査手順。非公開プロジェクトの名前・パス・設定値を含めない |
| 各プロジェクトの `AGENTS.md` | そのプロジェクトの検証コマンド、構成、公開時の注意点 |
| 各プロジェクトの文書・設定 | Firebase のプロジェクト ID、Hosting target、workflow、公開先など |

README は利用者向けの入口とし、詳細手順の本文は目的別の文書にまとめる。
共通指示には、安定した動作に必要な判断規則を残す。解決済みの不具合や作業の経緯は Git の履歴で確認する。
認証情報の値はどの文書にも保存しない。

Firebase 公開認証の手順は **グローバル配布用の `src/.codex/AGENTS.md` から
`~/git/dotfiles/docs/firebase-deploy-auth.md` を参照している**。
Chrome / Playwright の接続手順も同様に参照する。
対象の作業時に手順を読み、実際のプロジェクト設定と権限を確認する。
個別プロジェクトの認証方式・公開先は、そのプロジェクト内に記載する。

[公式の指示ファイル読み込み順](https://learn.chatgpt.com/docs/agent-configuration/agents-md)では、
グローバル指示にプロジェクト内の指示を重ねる。同じ階層の `AGENTS.override.md` が優先される。

## 会話から得た知見の反映

共通指示から [共通知見](learnings.md) を参照し、作業に必要な項目を読み、
作業の区切りに再利用できる知見を抽出・統合する。
ユーザーが共通方針として明示した内容や、適用条件を確認できた事実を対象にする。
公開する前に、本文・リンク・コード例・コミット・PR から非公開の対象を特定できないか確認する。

これは各作業で行う文書更新で、定期実行や過去の全チャットの自動収集は設定しない。
`learnings.md` 自体は指示ファイルとして自動読み込みされないため、共通指示を配置・同期して利用する。

## Codex のプロジェクト登録と初回スレッド

新しいリポジトリは、[リポジトリ作成時のチェックリスト](repository-maintenance.md#新規リポジトリ作成時のチェックリスト)に沿って用意する。
通常は [Cloud で作業を始める](codex-cloud.md#リポジトリごとの移行手順)。
以下は PC で実行する場合の手順。
Codex で作業する PC と、そこで実際に開けるチェックアウトのフォルダーを確認する。

### プロジェクトを登録してスレッドを作る

1. デスクトップアプリの「プロジェクト」の［＋］から［ローカル］を選び、
   ソースフォルダーにリポジトリを指定して作成する。
   登録済みなら対象のプロジェクトを開く。
   複数のソースフォルダーがある場合は、開発するリポジトリを主フォルダーにする。
   Windows native から WSL のフォルダーを選ぶときは、[実体を確認した `\\wsl$\...`](windows-setup.md#wsl-の作業ディレクトリを確認する)を使う。
2. プロジェクト内で新しいスレッドを作り、実行先を［ローカル］にする。
   アプリ用ツールでは、`list_projects` で対象を確認し、`create_thread` にその `projectId` を渡す。
   同じ作業のスレッドがすでにある場合は、その作業先を確認して続ける。
3. 別の会話から引き継ぐ場合は、確認済みの仕様、未決事項、次に行う作業を最初のメッセージに入れる。
   プロジェクト内の `README.md` や `AGENTS.md` が正本なら参照先を示す。
   受領までの依頼なら、引き継ぎ先にも受領までと伝える。
4. 作成後は、スレッドの所属プロジェクト、実際の作業フォルダー（`cwd`）、最初のメッセージを確認する。
   アプリ用ツールでは `read_thread` の結果と一覧を照合する。
   移動・引き継ぎ・再開時も、目的のフォルダーと保存された `cwd` が表記まで一致するか確認する。
   ずれがあれば[作業先の修正手順](#codex-の作業ディレクトリを修正する)を使う。
   引き継ぎの報告には、そこで開けるスレッドのリンクか、プロジェクト名とスレッド名を添える。

[公式のローカルプロジェクト手順](https://learn.chatgpt.com/docs/projects#use-local-projects-for-folders-and-codebases)。

作業フォルダーを指定した下書きを渡す場合は、デスクトップ用の `codex://new?path=...` を使える。
確認済みの絶対パスを URL エンコードし、必要なら `prompt` も付ける。
利用者が下書きの内容と作業先を確認して送信する。
保存したプロジェクトへの所属は、作成後に一覧で確認する。
[公式のチャットを開くリンク](https://learn.chatgpt.com/docs/reference/commands#deep-links)。

### ローカルプロジェクトが一覧に出ないとき

対象の PC とアカウントを確認し、デスクトップアプリのプロジェクト一覧と登録フォルダーを確認する。
未登録で、現在のツールに登録する操作がない場合は、利用者がフォルダーを選択して登録する。
登録後に同じプロジェクトでスレッド作成を続ける。

Windows の実行環境で WSL の登録先を開けない場合は、[WSL の作業先の確認手順](windows-setup.md#wsl-の作業ディレクトリを確認する)を使う。
同じチェックアウトを開けるパスが確認できたら、そのプロジェクトのフォルダー設定を更新して読み戻す。

一覧ツールにローカルプロジェクトが出ない場合や、作成時に `Unknown projectId` が返る場合は、登録済みのプロジェクトから作成する。
プログラムから続ける必要がある場合は、同じ PC と Codex の保存先で、次の App Server の操作を利用できるか確認する。

1. 利用中の CLI の対応は `codex app-server generate-json-schema --experimental --out ...` で確認する。
   一時的な `stdio://` 接続を使うときは UTF-8 の JSON Lines で送受信する。
   `initialize` と `initialized` の後、`project/list` で対象のプロジェクト ID と `roots` を照合する。
   一覧がページに分かれる場合は `nextCursor` を使う。
   同じチェックアウトのパス表記を修正する場合は、`project/update` 後に `project/list` で読み戻す。
2. `thread/start` に照合済みの `projectId` と `cwd` を渡す。
   `turn/start` で最初のメッセージを渡す。
   `thread/read` で所属と作業先を確認し、`thread/turns/list` でメッセージを読み戻す。
3. 一時接続を終了してデスクトップ側で開発を続ける場合は、引き継ぎの受領を確認する短い応答まで待つ。
   接続を閉じた後に同じスレッドを開き、開発開始まで依頼されていればそのスレッドに作業を引き継ぐ。

作成や送信の応答が途中で切れた場合は、再試行の前に作成済みのスレッド ID と保存状態を調べる。
確認・修正にはアプリや App Server の操作を使い、保存ファイルやデータベースの直接編集は避ける。
[公式の Codex App Server 手順](https://learn.chatgpt.com/docs/app-server)。

## Codex の作業ディレクトリを修正する

Codex はチャットごとに作業先（`cwd`）を保存する。
プロジェクトの登録先を更新した後も、既存チャットには旧パスが残ることがある。
Windows native で WSL を使う場合は、[接続先で確認した `\\wsl$\...`](windows-setup.md#wsl-の作業ディレクトリを確認する)と照合する。
コマンドの `workdir` や `wsl.exe --cd` の指定は、そのコマンドだけに適用される。
現在のスレッドにずれがあれば、確認済みの作業先を明示して作業を続ける。
保存済みの `cwd` が未修正であることを伝え、対象の応答が終わってから別のスレッドで修正する。

既存チャットを修正するときは、[利用中の App Server の操作を確認](#codex-のプロジェクト登録と初回スレッド)してから、次の手順を使う。

1. `thread/read` で対象の ID と `cwd` を確認し、登録済みなら `project/list` の対応する `roots` と照合する。
   変更先が同じ作業ツリーの同じフォルダーだと確認できたスレッドだけを対象にする。
   変更前に `thread/turns/list` と `thread/items/list` を全ページ読み、履歴を照合できるようにする。
2. 実行中のターンが終わり、ほかの App Server が対象スレッドを保持していない状態で更新する。
   同じスレッド ID と確認済みの `cwd` を指定して `thread/resume` を実行する。
   新しいターンを開始せず、`thread/settings/update` で `cwd` を保存する。
3. 接続を閉じ、アプリまたは別の App Server 接続で同じスレッドを読み直す。
   `thread/read` と `thread/list` で同じ ID に意図した表記の `cwd` が保存されたことを確かめる。
   変更前と同じ方法で履歴を取得し、やり取りの順序と内容を照合する。

複数のチャットを修正する場合は、先に 1 件を修正する。
変更前のやり取りを同じ内容で読み戻せることを確認してから、残りを修正する。
更新したチャットは最近の一覧の上に移動する場合がある。
履歴を照合する際は一致したかを記録し、会話の本文や認証情報を出力しない。
保存ファイルやデータベースの直接編集は避ける。

### 別の接続がスレッドを保持しているとき

`thread/resume` が `already has an active writer` などで失敗したら、
対象を開いている端末で別のチャットに切り替え、保持している側で `notLoaded` になるのを待つ。
別途起動した App Server で `notLoaded` でも、元の接続では `idle` のままの場合がある。
既定では、最後の購読が外れてからアイドル状態が 60 秒続くと[読み込みが解除される](https://learn.chatgpt.com/docs/app-server#unsubscribe-from-a-loaded-thread)。
ロックを削除したり、別の接続を強制終了したりしない。

保持が続く場合は、対象だけを[一時的にアーカイブしてすぐに戻す方法](https://learn.chatgpt.com/docs/app-server#archive-a-thread)もある。
子スレッドもアーカイブされ得るため、子スレッドや実行待ちの処理がなく、
作業ツリーや定期タスクに影響しないと確認できた場合に限る。
解除後に通常の一覧で元の ID と履歴を照合し、書き込みが解放されてから修正を再試行する。

## Windows と WSL の定期タスク

移行前に [定期タスクの切り替え](codex-cloud.md#定期タスクの切り替え)を確認する。
Windows native で WSL を使う定期タスクには、
予定実行で動作を確認した専用スレッドを再利用する（`heartbeat`）。
毎回別スレッドを作る方式（`cron`）では、スレッドの作成に成功しても、
タスク本文の開始前や WSL コマンドの実行時に止まることがある。
専用スレッドで使えた追加権限の自動審査も、別スレッドで使えるとは限らない。

### 実行が止まった段階を調べる

実行時に PC とデスクトップアプリが起動していることを確かめる。
[作業先にアクセスできるか](windows-setup.md#wsl-の作業ディレクトリを確認する)も確認する。
「有効」や次回予定の表示に加え、実行履歴と対象スレッドの指示・応答・処理結果を照合する。
ログからは時刻・対象タスク・エラーの要点だけを取り出し、認証情報や会話本文を出力しない。

| 症状 | 確認すること |
| --- | --- |
| 結果がないまま進行中と表示される | Windows 形式のパスを WSL に渡す際の `AbsolutePathBuf deserialized without a base path` は[公開 Issue](https://github.com/openai/codex/issues/27567)と照合する。 |
| WSL 上のプロジェクトでスレッドだけが作られ、処理が始まらない | Windows 版 Git が UNC パスで `detected dubious ownership` を出すと、リポジトリのルートを取得できない。WSL 側の所有者と Windows 側のパスを確認する。 |
| Windows 側のフォルダーで処理が始まり、`wsl.exe` が `Wsl/E_ACCESSDENIED` で止まる | 予定実行に適用された[承認ポリシー](https://learn.chatgpt.com/docs/automations?surface=app#permissions-and-security-model)を確認する。`approval_policy = "never"` では追加権限を要求して再試行できない。 |

所有者と実体を確認した作業先に限り、Windows 版 Git の読み取りコマンドに
`-c` で [`safe.directory`](https://git-scm.com/docs/git-config) を指定し、通常実行と比較できる。
検証のために信頼設定を永続化したり、すべての作業先を信頼したりしない。
Git が作業先を取得できても、予定タスクから WSL を起動できるかは別に確認する。

### 実行方式を再確認する

アプリや Git の更新、実行環境・権限の変更後は、既存の予定を維持したまま再検証する。
手動実行の成功やアプリ再起動後の表示だけで解消と判断しない。

1. 本番と同じ作業先に、試したい方式で一時的な予定を作る。
   ファイルの変更や外部通信を伴わない内容で、指示の受信と応答を確かめる。
2. WSL 上の Git を使う場合は、予定実行から `wsl.exe` で対象の作業先を指定する。
   `git rev-parse --show-toplevel` が終了コード 0 で想定したルートを返すか確認する。
3. 毎回別スレッドにする場合は、複数回のスレッド ID が異なり、各回で必要な処理が成功したことを確かめる。
4. 検証用の予定だけを削除し、既存の設定が変わっていないことを確認する。

利用者が指定した実行方式を無断で変えず、内部データベースや保存ファイルを直接編集しない。
専用スレッドを新設する場合は、通常のスレッドを作り、そこに予定を紐付ける。
切り替え時は作業内容・曜日・時刻・通知設定を維持し、モデル設定が変わる場合は利用者に確認する。
前回の結果を使う作業は、新しいスレッドからも必要な値を参照できるようにする。

## Codex のスレッドが見つからないとき

通知やリンクからチャットを開けないときは、まず同じスレッドが接続先の PC に残っているか確認する。
通知から開いた結果と、アプリ内のタスク一覧から開いた結果をそれぞれ確認する。

### Android のタスク一覧を確認する

1. ChatGPT アプリの「Codex」または「Remote」から、作業を実行した PC を選ぶ。
   タスク一覧で絞り込みを解除できる場合は解除する。
   一覧の読み込みが終わったらタイトルを探す。
2. PC 本体で同じタイトルやスレッド ID を探し、最後のやり取りまで開けることを確認する。
   PC でピン留めした場合は、Android でもその PC の一覧にピン留めが表示されるか確認する。
   別の接続済み端末があれば、同じ PC とスレッドの表示を比べる。
3. 一台の Android だけで見えない場合は、ChatGPT アプリを開き直す。
   改善しなければ、Android の設定で「アプリ」→「ChatGPT」→「強制停止」を選ぶ。
   その後はアプリアイコンから起動し、同じ PC の一覧を確認する。
   続く場合は、Android の設定で「アプリ」→「ChatGPT」→「ストレージとキャッシュ」→
   「キャッシュを削除」を試す。削除対象は端末の一時データで、設定の表示名は機種によって異なる。
4. Android で同じ PC の一覧に戻り、対象のスレッドから本文を開けることを確認する。
   PC で本文を読める間は、PC から作業を再開できる。
   `codex://threads/…` はデスクトップ用のリンクで、Android ではアプリ内の一覧から探す。

PC が接続先に出ない場合は、両端末のアカウントとワークスペースを確認する。
PC がオンラインで起動中で、デスクトップアプリのリモート接続が有効かも確認する。
Windows での確認手順は [PC とアプリの起動状態](windows-setup.md#windows-と-chatgpt-の起動状態を確認する)を参照する。
[OpenAI のリモート接続手順](https://learn.chatgpt.com/docs/remote-connections#troubleshooting)。
[Google のアプリのキャッシュ削除手順](https://support.google.com/pixelphone/answer/9454904?hl=ja)。

### PC のタスク一覧で見つからないとき

1. 通常の一覧とアーカイブを確認する。
   対象がアーカイブにあれば、同じタイトルや ID を確認してアーカイブを解除する。
2. Windows と WSL を切り替えた後なら、両方の履歴を確認する。
   既定の保存先は、Windows アプリでは `%USERPROFILE%\.codex`、WSL 内の CLI では `~/.codex`。
   `CODEX_HOME` を設定している場合は実際の値を確認する。
   CLI の履歴にあれば、その環境で `codex resume <スレッドID>` を使って再開できる。
3. 一覧で判断できない場合は、利用できる Codex の履歴検索機能で通常とアーカイブを全ページ確認する。
   App Server では `thread/list` の `archived` を切り替え、`nextCursor` がなくなるまで取得する。
   ID が分かる場合は `thread/read` や履歴の取得機能で、対象と最後のやり取りを確認する。

バックアップからの復元が必要な場合は、現在の履歴も先に別の場所へバックアップする。
稼働中の SQLite は SQLite のバックアップ機能を使ってコピーする。
既存の履歴との統合は、別の検証環境でスレッド ID、最新のやり取り、既存の履歴を照合してから行う。
[Windows と WSL の保存先](https://learn.chatgpt.com/docs/windows/windows-app#windows-subsystem-for-linux-wsl)。
[Codex CLI の再開](https://learn.chatgpt.com/docs/cli/reference#codex-resume)。
[Codex App Server の履歴取得](https://learn.chatgpt.com/docs/app-server)。

表示の問題が続く場合は、通知の時刻、アプリのバージョン、接続先、別端末での表示結果を控える。
サポートに伝えるときは、どの経路で一覧や本文が開けたかを添える。
会話の本文や認証情報は記録に含めない。

## 配置と同期

`bin/install.sh` は `src/.codex/AGENTS.md` を `~/.codex/AGENTS.md` へリンクする。
`CODEX_HOME` があれば、その絶対パスにもコピーする。
WSL で未指定なら Windows 側の `CODEX_HOME`、次に `%USERPROFILE%\.codex` をコピー先に使う。
Windows アプリ用には通常ファイルを配置する。認証・履歴・その他の設定は同期しない。

**編集先は `src/.codex/AGENTS.md`。Windows 側のコピーは編集・pull だけでは更新されない。**
`u` で再適用するか、パッケージ更新を伴わない次のコマンドを WSL 内で実行する。
独自の `CODEX_HOME` がある場合は対象アプリと同じ保存先を指定しておく。

```bash
bash -c 'source "$HOME/git/dotfiles/bin/install.sh"; setOptions; setCodexInstructions'
```

このコマンドは現在のチェックアウトからコピーし、リポジトリの取得・更新はしない。
指示の読み込みには新しいセッションを開始する。
WSL 内の Codex CLI の既定保存先は `~/.codex` で、Windows アプリとは別になる。

## 共通スキル

複数のリポジトリで使う公開可能なスキルは `src/.agents/skills/<skill-name>/SKILL.md` に置き、
セットアップで `~/.agents/skills` 以下へファイル単位でリンクする。
特定リポジトリ用のスキルは、そのリポジトリで管理する。
dotfiles 自身を作業するときは、チェックアウト内の `src/.agents/skills/<skill-name>/SKILL.md` を原本として参照する。
`~/.agents/skills` はセットアップ後の配置先なので、未配置の環境でも原本はリポジトリ内から読める。

- `japanese-commit`: 日本語の件名と複数行の本文に変更内容・理由・検証結果を書く。
- `npm-vulnerability-remediation`: Dependabot の検知を確認し、対象を絞って依存更新・検証する。
- [`repository-docs-maintenance`](../src/.agents/skills/repository-docs-maintenance/SKILL.md) は、実装と文書を照合し、重複する手順を統合する。
- [`web-app-common-review`](../src/.agents/skills/web-app-common-review/SKILL.md) は、共通の Web 方針と対象アプリの実装を照合する。

スキルの Python 検証には[共通の仮想環境](development-tools.md#スキル用-python)を使う。
スキルを削除・改名した場合は、配置先に残る古いリンクも削除する。

## Codex Cloud に共通指示を配布する

共通指示の正本は [`src/.codex/AGENTS.md`](../src/.codex/AGENTS.md) 一つ。
作業リポジトリの `AGENTS.md` には Cloud でだけ使う短い参照を置き、本文は複製しない。
Cloud ではタスクの初回作業前に、環境が用意したファイルか公開 GitHub の原本を読み、
必要な節を使う。文章作成・報告には「読みやすい文章のルール」も使う。
OS が限定された手順は該当する環境だけで使う。ローカルの配置は従来どおり。

リポジトリを初めて対象にするか、参照の書式を更新するときだけ、
dotfiles を更新して次を実行する。複数のリポジトリも一度に指定できる。

```bash
python3 ~/git/dotfiles/bin/sync-codex-agents.py /path/to/repo
python3 ~/git/dotfiles/bin/sync-codex-agents.py /path/to/repo --write
python3 ~/git/dotfiles/bin/sync-codex-agents.py /path/to/repo --check
```

通常実行は差分表示のみ。`--write` は共通指示の管理ブロックだけを更新し、
従来の本文入りブロックを短い参照に置き換える。`--check` は差分があると終了コード 1 を返す。
個別ルールや Next.js 管理欄は維持する。`AGENTS.override.md` があればそちらを先に確認する。
差分を確認して PR と CI を通し、Cloud が使うブランチに反映する。
**正本の本文を直すたびに作業リポジトリへ PR を送る必要はない。**

新しい Cloud 環境では参照を導入済みの作業リポジトリを選ぶ。
必要に応じて、セットアップで公開リポジトリを作業リポジトリの外に用意し、環境を保存・公開する。
これは任意で、一括インストール・GitHub の追加権限・gitignore は不要。

```bash
git clone --depth 1 --single-branch --branch main https://github.com/hidebiyori/dotfiles.git /workspace/.codex-dotfiles
```

キャッシュを置いた環境で原本を更新するときは、セットアップで
`git -C /workspace/.codex-dotfiles pull --ff-only` を実行して再公開する。
キャッシュなしの場合はタスク側で公開原本を取得する。取得できなければ未参照と報告する。
別の場所にファイルを置くだけでは自動読み込みを保証できないため、作業リポジトリの参照を入口にする。
実行中のタスクに更新済みスナップショットが配られることは前提にしない。
スレッド名の変更はクライアントの機能に依存する。
[Codex Cloud のリポジトリ更新](https://learn.chatgpt.com/docs/environments/cloud-environments#reuse-and-update-saved-state)。
