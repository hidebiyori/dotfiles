# Firebase / GitHub Actions の公開認証

ローカルの Firebase 管理操作と、GitHub Actions の Firebase Hosting 公開で使う認証の共通手順。
Secret が見つからない場合も、認証に使える設定と権限を確認してから、
不足している操作を判断する。認証情報の値は文書・チャット・ログへ残さない。
この汎用手順は共通 `AGENTS.md` から参照する。実際のプロジェクト ID・Hosting target・
認証方式・workflow は対象プロジェクト内で管理する。

## 初回公開に PC が必要か判断する

Hosting サイト、公開ワークフロー、GitHub Actions の認証がそろっていれば、
初回から PC なしで公開できる。
新しいリポジトリやサイトでは、次の順に確認する。

1. Codex Cloud で[既存設定](#既存設定を確認する)を調べる。
   Hosting サイトの有無と target の対応、公開元のリポジトリと
   [公開用の権限](#github-actions-からの公開)を確認する。
   同じ Firebase プロジェクトで別のサイトが自動公開できても、
   新しいリポジトリの認証が通るとは限らない。
2. サイト作成や Workload Identity Federation（WIF）・IAM の設定が必要なら、
   管理権限を使える環境で不足分だけを設定し、反映された権限と認証条件を照合する。
   管理権限を PC でしか使えない場合は、
   [対象のコミットと設定手順を PC に引き継ぐ](codex-cloud.md#例外の工程を-pc-に引き継ぐ)。
   PC の認証情報を Cloud や GitHub にコピーしない。
   Spark を維持し、課金の有効化や長期鍵の発行は行わない。
3. 設定後は GitHub Actions で[公開結果を確認する](#公開結果の確認と再実行)。
   以降は公開先や認証条件に変更がなければ、通常の PR とマージで公開する。

## 既存設定を確認する

1. 対象と別プロジェクトの `.github/workflows/`、`firebase.json`、
   `.firebaserc`、デプロイスクリプトを読む。対象の Firebase プロジェクトと
   Hosting target を確認し、別サイトの認証をそのまま流用しない。
2. 過去チャットや記録から、サービスアカウント鍵、GitHub Secret、
   WIF のどれを設定したかを調べる。
   Secret の値を取得・表示する必要はない。
3. 導入済み CLI と認証設定の有無を調べる。設定全体や環境変数の一括表示はしない。

```bash
command -v gcloud
command -v firebase
command -v gh
gh secret list --repo OWNER/REPO
test -f "$HOME/.config/gcloud/application_default_credentials.json"
test -f "$HOME/.config/configstore/firebase-tools.json"
```

既存 workflow が Secret を使っていることと、現在のアカウントがその Secret を
新しいリポジトリへ設定できることは別に確認する。GitHub は既存 Secret の本文を
読み戻せない。ローカル認証がある場合は、新しい鍵を探したり作ったりする前に使える権限を調べる。

## 共有 Firebase プロジェクトに Hosting サイトを追加する

既存の Firebase プロジェクトには、アプリ専用の Hosting サイトを追加できる。
Authentication や Firestore を共用する場合は、対象の認証設定とデータベースを確認する。
同じ Firestore データベースを使うアプリは、読み書きの利用枠を共有する。
合計の利用量を確認し、Spark の範囲で構成する。
[Firebase のマルチサイト構成](https://firebase.google.com/docs/hosting/multisites)・[Firestore の使用量と上限](https://firebase.google.com/docs/firestore/quotas)

1. アプリの `.firebaserc` にプロジェクトを指定し、専用の Hosting サイトを target に対応付ける。
   `firebase.json` と公開 workflow で、その target を公開対象にする。
   公開コマンドは [GitHub Actions からの公開](#github-actions-からの公開) を参照する。
2. 既存の Google ログインを使う場合は、新サイトが承認済みドメインに含まれることを確認する。
   `authDomain` と OAuth のリダイレクト先の対応を確認し、新サイトでログインを検証する。
   共有する認証設定を変更した場合は、既存サイトでも確認する。
   [Google ログインのリダイレクト ドメイン](https://firebase.google.com/docs/auth/web/google-signin#customizing-the-redirect-domain-for-google-sign-in)
3. 共有 Firestore を使う場合は、アプリ用のデータパスとアクセス条件を決める。
   本人専用のデータは、許可した UID に読み書きを限定する。
   Rules とインデックスは、共有データベースの設定を管理しているリポジトリで更新する。
   新しいアクセス条件と既存アプリのアクセスを検証してから反映する。

## gcloud の通常アカウントがない場合の ADC

gcloud CLI のログインと Application Default Credentials (ADC) は別の設定。
通常の gcloud コマンドにアクティブアカウントがなくても、既存 ADC を
コマンド単位で指定すると利用できる場合がある。`HOME` 等のシステム変数は書き換えない。

```bash
CLOUDSDK_AUTH_CREDENTIAL_FILE_OVERRIDE="$HOME/.config/gcloud/application_default_credentials.json" \
  gcloud projects describe PROJECT_ID --format='value(projectId)'
```

これが通れば、同じ指定で必要な管理権限を読み取り確認する。
プロジェクトの読み取り成功だけでは、API 有効化・IAM 変更・公開権限までは証明できない。
失敗時は認証失敗と権限不足を区別し、実行結果に応じて必要なログインや権限を伝える。
ADC の JSON、refresh token、access token、秘密鍵は表示しない。

## ADC がない場合の既存 Firebase CLI ログイン

Firebase CLI、gcloud CLI、ADC、GitHub Actions の OIDC は別の認証経路。
ADC の不在や CLI が PATH にないことだけで、再ログインが必要とは判断しない。
導入済みツールの配置と、操作する環境の既存ログインを先に確認する。
Windows と WSL / Linux の保存先は分けて確認し、認証ファイルを複製しない。

Linux / WSL の通常の CLI 保存先は `~/.config/configstore/firebase-tools.json`。
内容を表示せず、ログイン・短期トークン・有効期限の有無だけを調べる。
利用可能な短期アクセストークンをメモリ内で再利用し、期限切れの場合は
導入済み CLI の既存ログインの更新処理を使う。トークンやクライアント秘密情報を
別ファイル・チャット・ログ・コミットへ保存しない。

gcloud で使う場合は、既存ログインの短期アクセストークンを
設定用プロセスの環境変数 [`CLOUDSDK_AUTH_ACCESS_TOKEN`](https://docs.cloud.google.com/sdk/docs/authenticate) にだけ渡す。
シェルの履歴や常設の環境変数に残さない。
対象のプロジェクト番号を照合し、必要な管理権限を確認してから設定する。

Firestore の Node.js SDK で再利用する場合は、最初のデータ操作より前に認証を設定する。
SDK が使う `google-gax` の依存経路から互換性のある `GoogleAuth` と `OAuth2Client` を読み込み、
短期トークンを設定した `OAuth2Client` を `GoogleAuth` の `authClient` に渡す。
Firestore の `auth` には、その `GoogleAuth` を渡す。

```javascript
// client は短期トークンを設定済みの OAuth2Client、db は対象の Firestore。
const auth = new GoogleAuth({ projectId, authClient: client });
db.settings({ auth });
```

接続設定と管理コマンドは同じプロセス・同じ Firestore インスタンスを使う。
別プロセスへメモリ内の設定は引き継がれない。
この方法は Linux / WSL の導入済み SDK で読み取りを確認した接続方法であり、
CLI・SDK の配置や依存バージョンを変えた場合は、対象データの読み取りだけで再確認する。

プロジェクト管理 API の成功と、対象 Firestore データの取得成功は別に確認する。
追加スコープ要求の `restricted_client` や SDK の認証エラーだけで既存ログイン全体を無効とせず、
SDK 設定・有効期限・通信・対象データへの権限を切り分けてから再認証の必要性を判断する。

## GitHub Actions からの公開

新しい設定は Google WIF と GitHub OIDC を優先し、長期サービスアカウント鍵を作らない。
既存の設定がある場合は、pool・provider・サービスアカウントのメタデータと IAM を確認し、
同じ用途の設定を重複作成しない。

- GitHub OIDC issuer は `https://token.actions.githubusercontent.com/`。
- provider の mapping は `google.subject=assertion.sub` に加え、制限に使う
  `repository_id`、`repository_owner_id`、`ref`、`event_name` を対応させる。
- provider の condition をリポジトリと所有者の数値 ID、
  `refs/heads/main`、`push` に限定する。数値 ID は GitHub API のメタデータで確認する。
  リポジトリ名だけを制限に使うと、削除後に名前を再利用される可能性がある。
  公開元を特定のワークフローに絞る場合は、
  [`workflow_ref`](https://docs.github.com/en/actions/reference/security/oidc) も mapping と条件に加える。
  ファイル名やブランチを変えるときは条件も見直す。
- 公開専用サービスアカウントを使い、該当リポジトリの federated principal にだけ
  `roles/iam.workloadIdentityUser` を付与する。principalSet は
  `attribute.repository_id/REPOSITORY_NUMERIC_ID` に限定する。
  Firebase Hosting の公開用ロールは `roles/firebasehosting.admin`。
  Firebase CLI で公開する場合は追加で `roles/serviceusage.apiKeysViewer` が必要。
  [Hosting REST API](https://firebase.google.com/docs/hosting/api-deploy) を直接使う場合は、
  呼び出す API に必要な権限を確認する。
  対象 CLI・サイト・Firebase プロジェクトの既存 IAM を確認し、Owner 権限で代用しない。
- workflow は検証が成功した後、`main` の `push` だけで公開する。
  PR の検証 job に公開認証は与えない。認証 job の `permissions` には
  `contents: read` と `id-token: write` を設定する。
- `actions/checkout` の後に `google-github-actions/auth` を実行し、
  `workload_identity_provider` と `service_account` を指定する。
  CLI が ADC を使う場合は一時認証ファイルを作る。
  REST API に短期トークンを直接渡す場合は `token_format: access_token` と
  `create_credentials_file: false` を指定し、公開ステップの環境変数にだけトークンを渡す。
  action の現行仕様と参照するコミットは公式リポジトリで確認する。
- provider resource name とサービスアカウント email は秘密鍵ではないため、
  対象リポジトリの設定として管理できる。生成された一時 ADC ファイルは Git 管理に含めず、
  artifact にも保存しない。

provider condition のテンプレート（数値 ID を確認して置き換える）:

```text
assertion.repository_id=='REPOSITORY_NUMERIC_ID' && assertion.repository_owner_id=='OWNER_NUMERIC_ID' && assertion.ref=='refs/heads/main' && assertion.event_name=='push'
```

共有 Firebase プロジェクトでは、公開用ロールの権限が他のサイトにも及ぶため、
公開先を処理内でも制限する。
CLI は `firebase deploy --only hosting:TARGET --project PROJECT_ID` で target を絞る。
REST API はリクエスト先のサイト ID を target の対応先と照合する。
リポジトリに公開用スクリプトがあれば、その検証済みコマンドを使う。
別サイトの公開や新しい認証設定の作成は、依頼の範囲と現在の権限を確認してから行う。

## 公開結果の確認と再実行

- OIDC 認証で `invalid_target` が出たら、ワークフローが指定するプロジェクト番号、
  pool と provider の ID、Google Cloud 側での存在と有効状態を照合する。
  設定直後は反映を待つ。
- 認証に失敗した実行の SHA が現在の `main` と一致する場合は、
  設定反映後に失敗したジョブを再実行する。
  `main` が更新されていたら、最新コミットの公開ワークフローを確認する。
- 対象の SHA で検証、OIDC 認証、Hosting 公開、公開後の照合が成功したかを確認する。
  公開のスキップや手動公開の成功は、自動公開の成功と区別する。
  本番の版情報と代表 URL の応答、ファイルの内容またはハッシュを公開対象と照合する。

公開先への接続が制限されている場合は、[Codex Cloud からの公開確認](repository-maintenance.md#codex-cloud-からの公開確認)を参照する。

参考: [Google のデプロイパイプライン向け WIF 手順](https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines)、
[Google GitHub Actions auth](https://github.com/google-github-actions/auth)、
[Firebase Hosting の IAM ロール](https://firebase.google.com/docs/projects/iam/roles-predefined-product#hosting)。
