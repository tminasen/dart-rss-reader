# dart-rss-reader

Dart 製の RSS リーダー（フロントエンド: Jaspr / バックエンド: Shelf）。

## 構成

Dart の [pub workspaces](https://dart.dev/tools/pub/workspaces) を使ったモノレポです。

| パッケージ | 役割 |
|---|---|
| `packages/shared` | server と web で共有するコード |
| `packages/server` | Shelf によるバックエンド |
| `packages/web` | Jaspr によるフロントエンド |

## 必要な環境

### Docker Compose で起動する場合
- Docker（Docker Compose V2）

### ローカルで直接起動・開発する場合
- Dart SDK 3.13.0 以上 3.15.0 未満（jaspr 0.24.0-beta.2 と build_web_compilers 4.8.12 の SDK 制約による）
- Jaspr CLI 0.24.0-beta.2（`dart pub global activate jaspr_cli 0.24.0-beta.2`）

## セットアップ（ローカル直接実行・テスト用）

```sh
dart pub get
```

## 起動方法

### 1. Docker Compose で起動する（推奨）

リポジトリルートで次を実行すると、web を同梱した `server` の 1 コンテナ（ポート `8080`）がビルド・起動します。web（`index.html`・`main.client.dart.js`・`main.css`）は server が `STATIC_DIR` から配信し、API と同じオリジンから読み込まれます。

```sh
docker compose up --build
```

- 起動後、ブラウザで `http://localhost:8080` を開くと記事を閲覧できます。
- バックグラウンドで起動する場合は `docker compose up -d --build` を使用します。
- `server` は起動直後と、その後は一定間隔（既定 30 分）で対象フィードを巡回して SQLite に保存します。取得完了までの間は画面に「タイトル未取得」「最終取得 未取得 ・ 全0件」と表示されます。

#### 読み込み先フィードの変更（Docker Compose）

既定の読み込み先フィードは `https://tminasen.dev/rss/feed.xml` です。別のフィードや複数のフィードを読み込む場合は `FEED_URLS` 環境変数（カンマ区切り）を指定して起動します。

```sh
FEED_URLS=https://example.com/feed.xml,https://example.org/rss.xml docker compose up --build
```

- イメージには `/app/bin/server`（既定のエントリポイント）・`/app/bin/crawl`（巡回を 1 回実行して終了）・`/app/bin/healthcheck`（`/healthz` の疎通確認。compose の healthcheck が使用）が入っています。実行ユーザーは root ではありません（`gcr.io/distroless/cc-debian12:nonroot`）。
- web は相対 URL（`API_BASE_URL` を空）でビルドされるため、コンテナ起動後に別のホスト名・ポートで公開しても API の向き先を変えずに動きます。
- 巡回だけを 1 回実行する場合: `docker compose run --rm --entrypoint /app/bin/crawl server`

#### 停止・データの永続化と初期化

- 停止するときは次のコマンドを実行します。`server` は `SIGTERM` を受けて進行中の巡回完了を待ってから SQLite を安全にクローズして終了します。

```sh
docker compose down
```

- SQLite データベースは名前付き Docker ボリューム `rss_reader_data`（コンテナ内 `/data/rss_reader.db`）に保存されるため、`docker compose down` 後に再び `docker compose up` しても購読情報と記事データは保持されます。
- 保存されたデータをすべて初期化したい場合は、`-v` オプションでボリュームごと削除します。

```sh
docker compose down -v
```

- 旧構成（root 実行のイメージ）で作成済みの `rss_reader_data` ボリュームは root 所有のため、root 以外で動く現在のイメージからは書き込めず、巡回が `attempt to write a readonly database` で失敗します。その場合は上記の `docker compose down -v` でボリュームを作り直してください（保存済みのデータは消えます）。

### 2. ローカルで直接起動する（Docker なし）

`dart pub get` を実行した上で、server（8080 番）と web の開発サーバー（8081 番）を別々のターミナルで起動します。開発サーバーは server とオリジンが異なるため、server の CORS（`ALLOWED_ORIGINS`、既定 `http://localhost:8081`）で許可しています。この方法では `STATIC_DIR` を指定しないため、server は API のみを返します。

```sh
# server（http://localhost:8080）
cd packages/server
dart run bin/server.dart

# web（http://localhost:8081）
cd packages/web
jaspr serve
```

- web の開発サーバーのポートは `packages/web/pubspec.yaml` の `jaspr.port` で 8081 にしています。
- web が呼ぶ API の URL は、既定で `http://localhost:8080` です。変える場合は `--dart-define` で指定します（Docker イメージでは空＝相対 URL でビルドします）。

```sh
jaspr serve --dart-define=API_BASE_URL=http://localhost:9000
```

- `jaspr serve` は標準入力が端末でないと止まります。バックグラウンドで動かすときは、標準入力を開いたままにしてください（例: `sleep 600 | script -q /dev/null jaspr serve`）。

### 3. 巡回を 1 回だけ実行する（CLI）

HTTP サーバーを起動せず、対象フィードを 1 回だけ巡回して終了する場合は `bin/crawl.dart` を実行します。`CRAWL_MODE=off` で起動したサーバーと組み合わせて外部スケジューラから定期実行する用途でも使えます。全フィードの取得に失敗した場合や設定・DB 初期化に失敗した場合はエラーを 1 行 JSON で出力し、終了コード `1` で終了します。

```sh
cd packages/server
FEED_URLS=https://example.com/feed.xml,https://example.org/rss.xml dart run bin/crawl.dart
```

## サーバーの環境変数

`server`（`bin/server.dart` / `bin/crawl.dart` / `bin/healthcheck.dart`）は次の環境変数で設定を変更できます（空文字は未指定として扱います）。

| 環境変数 | 既定値（直接起動 / Compose） | 説明 |
| --- | --- | --- |
| `FEED_URLS` | `https://tminasen.dev/rss/feed.xml` | 購読して巡回するフィードの URL（カンマ区切り、http / https、要素内空白不可） |
| `CRAWL_MODE` | `timer` | サーバー起動時の巡回モード（`timer` / `off`）。`off` のときは購読登録と定期巡回を行わない（`bin/server.dart` のみ参照） |
| `CRAWL_INTERVAL_MINUTES` | `30` | 巡回の間隔（正の整数・分、`bin/server.dart` の `CRAWL_MODE=timer` 時のみ参照） |
| `REPOSITORY` | `sqlite` | 保存先（`memory` / `sqlite` / `firestore`） |
| `DATABASE_PATH` | `data/rss_reader.db` / `/data/rss_reader.db` | `REPOSITORY=sqlite` のときの DB ファイルパス |
| `HOST` | `127.0.0.1` / `0.0.0.0` | 待ち受けホスト（空白不可） |
| `PORT` | `8080` | 待ち受けポート番号（1〜65535） |
| `STATIC_DIR` | 未指定（静的配信なし） / `/app/public`（Docker イメージ） | 静的ファイル（web のビルド成果物）を配信するディレクトリ。API のパス（`/healthz` `/feeds` `/articles`）が優先され、存在しないファイルは 404。存在しないディレクトリを指定すると起動に失敗する（`bin/server.dart` のみ参照） |
| `ALLOWED_ORIGINS` | `http://localhost:8081` | CORS で許可するオリジン（カンマ区切り、http / https、パスやクエリ不可） |

```sh
FEED_URLS=https://example.com/feed.xml,https://example.org/rss.xml CRAWL_INTERVAL_MINUTES=10 dart run bin/server.dart
```

- `FEED_URLS` を変えても、以前の URL の購読は DB に残りますが、巡回するのは現在の `FEED_URLS` に含まれる URL だけです。
- `REPOSITORY=firestore` のときは `DATABASE_PATH` を使いません。接続先は Firestore ライブラリが環境変数から決めます（プロジェクト ID は `GOOGLE_CLOUD_PROJECT`、エミュレータへは `FIRESTORE_EMULATOR_HOST`）。エミュレータに接続する場合も、実際に読み書きするときには `GOOGLE_CLOUD_PROJECT` が必要です。
- Firestore の本番利用では、記事の並べ替え（`baseDate` 降順、`seq` 昇順）に複合インデックスが必要です。`(default)` データベースの作成、`articles.articleJson` の単一フィールドインデックス除外、および複合インデックスの作成は `infra/firestore.tf` で管理しています（構築手順は「[Google Cloud への構築・初回デプロイ（Terraform）](#google-cloud-への構築初回デプロイterraform)」を参照してください）。

## 静的解析・フォーマット・テスト

```sh
# 静的解析
dart analyze --fatal-infos

# フォーマット検証
dart format --output=none --set-exit-if-changed .

# 全パッケージのテスト
bash tool/test_all.sh
```

### Firestore のテスト（エミュレータ）

Firestore 版リポジトリのテストは、環境変数 `FIRESTORE_EMULATOR_HOST` が未設定なら skip されます（`bash tool/test_all.sh` はエミュレータなしで通ります）。実際に実行するには、Docker でエミュレータを起動してから `packages/server` でテストします。

```sh
# エミュレータを起動する（ホスト側ポート 8085。既定の docker compose up では起動しない）
docker compose --profile firestore up -d firestore-emulator

# Firestore 版を含めてテストする
cd packages/server
FIRESTORE_EMULATOR_HOST=localhost:8085 dart test

# 後片付け（リポジトリのルートで実行する）
docker compose --profile firestore down
```

## Google Cloud への構築・初回デプロイ（Terraform）

個人利用を想定し、全リソースを `us-central1` に統一して無料枠内に収まるよう `infra/` 配下で Terraform 定義を管理しています。

### 管理対象ファイル（`infra/`）

| ファイル | 内容 |
| --- | --- |
| `versions.tf` | Terraform（`= 1.17.3`）・Google Provider（`= 8.12.0`）を完全固定・`backend "gcs" {}` |
| `.terraform.lock.hcl` | Google Provider 8.12.0 のチェックサム（`darwin_arm64`・`linux_amd64` の `h1:` と全プラットフォームの `zh:`）。コミット対象 |
| `.terraform-version` | tfenv などのバージョン管理ツール向けの Terraform バージョン（`1.17.3`） |
| `variables.tf` | 入力変数・バリデーション（`region` は `us-central1` 固定） |
| `terraform.tfvars.example` | 変数ファイルのテンプレート |
| `apis.tf` | 必要な Google Cloud API の有効化（`disable_on_destroy = false`） |
| `firestore.tf` | Firestore `(default)`（Native・削除保護有効・PITR 無効）、`articles.articleJson` インデックス除外、複合インデックス |
| `iam.tf` | サービスアカウント（`rss-web` / `rss-crawl` / `rss-scheduler`）と最小権限ロール（SA 鍵・`Editor`/`Owner` なし） |
| `artifact_registry.tf` | Artifact Registry `rss`（Docker、`us-central1`、直近 3 世代保持＋ドライラン制御） |
| `cloud_run.tf` | Cloud Run サービス `rss-web`（直接 IAP・最小 0 / 最大 2・`/healthz`）・ジョブ `rss-crawl`（`/app/bin/crawl`）・IAP / Scheduler の `roles/run.invoker` |
| `scheduler.tf` | Cloud Scheduler（30 分ごと `*/30 * * * *`、OAuth で `rss-crawl` 実行） |
| `monitoring.tf` | メール通知チャネル、`rss-crawl` 失敗アラート、$1 相当の予算アラート（既定 `JPY` 150 / 通貨・金額可変、支出上限 spend cap なし） |
| `deploy.tf` | GitHub Actions 用の Workload Identity プール・プロバイダ（このリポジトリの `main` のみ許可）とデプロイ用サービスアカウント `rss-deployer`・最小権限ロール |
| `outputs.tf` | `rss_web_uri`・`rss_crawl_job_name`・`artifact_registry_repository_url`・`service_account_emails`・`github_actions_workload_identity_provider`・`github_actions_deploy_service_account` |

### 1. 前提手順（プロジェクト・課金・state 用 GCS バケット）

必要なツール: Terraform `1.17.3`（`versions.tf` で完全固定。HashiCorp の CI 侵害 HCSEC-2026-64 を受け、2026-12-05 より前のリリースに固定しています）、`gcloud` CLI、Docker（コンテナイメージをビルドする場合）。

1. **Google Cloud プロジェクトの作成・課金有効化**
   - 組織なしの個人用 Google Cloud プロジェクトを作成します。
   - 請求先アカウント（Cloud Billing）を有効化し、対象プロジェクトにリンクします。
   - 実行アカウントにはプロジェクトの `Owner` 相当権限に加え、請求先アカウントの `roles/billing.costsManager`（または `roles/billing.admin`）が必要です（`google_billing_budget` 作成に必要）。
2. **Terraform state 用 GCS バケットの作成（`us-central1`）**
   ```sh
   gcloud storage buckets create gs://<TF_STATE_BUCKET> \
     --project=<PROJECT_ID> \
     --location=us-central1 \
     --uniform-bucket-level-access
   gcloud storage buckets update gs://<TF_STATE_BUCKET> --versioning
   ```
3. **ADC（Application Default Credentials）認証**
   ```sh
   gcloud auth application-default login
   gcloud auth application-default set-quota-project <PROJECT_ID>
   ```
4. **コンテナイメージについての前提**
   - `rss-crawl` は `command = ["/app/bin/crawl"]` で起動し、`rss-web` は `/healthz` の応答とフロントエンド配信を行います。`/app/bin/crawl` 同梱および web 統合は統合用 Dockerfile 変更（MTH-127）完了後に動作する前提です。
   - 未統合の状態で `rss-crawl` を実行するとバイナリ不在で失敗するため、初回デプロイでは統合済みイメージをビルド・push してから全体を適用してください（`variables.tf` の `container_image` 既定値は初回用プレースホルダですが、`rss-web` の `/healthz` 起動プローブ通過のため自前イメージの指定を推奨します）。

### 2. Google Cloud Console 手順（OAuth 同意画面・IAP 初回設定）

1. **OAuth 同意画面の設定（External）**
   - Google Cloud Console で「API とサービス」→「OAuth 同意画面」（または Google Auth Platform）を開きます。
   - User Type は **External**（組織なしプロジェクト）を選択し、アプリ名・ユーザーサポートメール・デベロッパー連絡先メールアドレスを設定します。
   - 公開ステータスは **「本番環境（In Production）」** へ公開します（「テスト」モードのままだとリフレッシュトークンが 7 日間で失効し、定期的な再認証が必要になります。IAP の基本スコープ `openid`・`email`・`profile` のみであれば Google 審査なしで公開可能ですが、実際の画面上の挙動は Console 実機で確認してください）。
2. **カスタム OAuth クライアント作成（必要な場合）**
   - 「認証情報」から Web アプリケーション用の OAuth クライアント ID を作成し、IAP 設定でカスタム OAuth クライアントとして指定できるようにします。
3. **IAP 初回有効化と適用順序**
   - API 有効化後、Console で IAP を初回有効化する前は IAP サービスエージェント（`service-<PROJECT_NUMBER>@gcp-sa-iap.iam.gserviceaccount.com`）が未作成となり、`roles/run.invoker` 付与が失敗する場合があります。
   - 下の「3. Terraform 実行・初回デプロイ手順」のとおり、基盤作成 → サービスエージェント作成／Console で IAP 確認 → 全体 `terraform apply` の順で進めてください。

### 3. Terraform 実行・初回デプロイ手順

1. **変数ファイルの作成**
   ```sh
   cd infra
   cp terraform.tfvars.example terraform.tfvars
   ```
   `infra/terraform.tfvars` を編集し、`project_id`、`billing_account_id`、`iap_allowed_member`（例: `user:you@example.com`）、`alert_email`、`feed_urls` などを設定します（`*.tfvars` は `.gitignore` で除外されています）。
   - **予算アラートの通貨・金額**: Cloud Billing Budgets API は請求先アカウントの通貨との一致を要求するため、請求先アカウントの通貨に合わせて `budget_currency_code` と `budget_amount` を設定します。既定値は `budget_currency_code = "JPY"`、`budget_amount = 150`（$1 相当）です。USD 建てアカウントの場合は `budget_currency_code = "USD"`、`budget_amount = 1` に変更してください。

2. **初期化・フォーマット・構文チェック**
   ```sh
   terraform init \
     -backend-config="bucket=<TF_STATE_BUCKET>" \
     -backend-config="prefix=dart-rss-reader"
   terraform fmt -check
   terraform validate
   ```
   `terraform init` はコミット済みの `.terraform.lock.hcl` に記録されたバージョンとチェックサムでプロバイダを取得します。`-upgrade` は付けず、実行後に `git status` で `.terraform.lock.hcl` に差分が出ていないことを確認してください。

3. **基盤リソースの先行適用（API・Artifact Registry・Firestore・SA）**
   ```sh
   terraform apply \
     -target=google_project_service.required \
     -target=google_artifact_registry_repository.rss \
     -target=google_firestore_database.default \
     -target=google_service_account.rss_web \
     -target=google_service_account.rss_crawl \
     -target=google_service_account.rss_scheduler
   ```

4. **コンテナイメージのビルドと push**
   リポジトリルートに戻り、Artifact Registry へイメージを push します（統合済み Dockerfile を使用）。Cloud Run は `linux/amd64` アーキテクチャで動作するため、ARM64 環境（Apple Silicon 等）からビルドする場合に備えて `--platform linux/amd64` を指定します。
   ```sh
   gcloud auth configure-docker us-central1-docker.pkg.dev
   docker build --platform linux/amd64 -f packages/server/Dockerfile -t us-central1-docker.pkg.dev/<PROJECT_ID>/rss/app:initial .
   docker push us-central1-docker.pkg.dev/<PROJECT_ID>/rss/app:initial
   ```
   push したイメージ URI を `infra/terraform.tfvars` の `container_image`（コメントアウトを外して設定）に記載します。

5. **IAP サービスエージェントの生成・IAP 初回確認**
   ```sh
   gcloud beta services identity create --service=iap.googleapis.com --project=<PROJECT_ID>
   ```
   あわせて Console 上で OAuth 同意画面が「本番環境」になっていること、IAP 設定（カスタム OAuth クライアント使用時）を確認します。

6. **全体のリソースを適用**
   ```sh
   cd infra
   terraform plan
   terraform apply
   terraform output
   ```
   `rss-web` および `rss-crawl` には `lifecycle { ignore_changes }`（コンテナイメージと、`gcloud` が書き換える `client`・`client_version`）を設定しているため、以後のデプロイ（GitHub Actions 等）でコンテナイメージが更新されても `terraform plan` の差分にはなりません。

7. **初回動作確認**
   - `terraform output -raw rss_web_uri` の URL へブラウザでアクセスし、IAP 認証画面経由で許可アカウントのみ閲覧でき、`/healthz` が HTTP 200 `ok` を返すことを確認します。
   - Cloud Run ジョブ `rss-crawl` を手動実行し、Firestore に記事が保存されること、また Cloud Scheduler から定期実行できることを確認します。
   - Cloud Monitoring 通知チャネルおよび予算アラート用のメール受信を確認します。

### 4. GitHub Actions からの自動デプロイ

`main` に push すると、`.github/workflows/deploy.yml` が次の順で実行されます。

1. テスト（`dart analyze`・`dart format` の検証・`bash tool/test_all.sh`）
2. イメージのビルドと Artifact Registry への push（`us-central1-docker.pkg.dev/<PROJECT_ID>/rss/app:<コミット SHA>`）
3. Cloud Run サービス `rss-web` とジョブ `rss-crawl` のイメージ更新（`gcloud run services update` / `gcloud run jobs update`）

#### 認証の仕組み

- サービスアカウント鍵は作りません。GitHub Actions の OIDC トークンを Workload Identity Federation で短期の認証情報に交換し、デプロイ専用のサービスアカウント `rss-deployer` の権限を借りて実行します（`infra/deploy.tf`）。
- Workload Identity プロバイダは `assertion.repository == "tminasen/dart-rss-reader" && assertion.ref == "refs/heads/main"` のトークンだけを受け付けます。`main` 以外のブランチや別リポジトリのワークフローは、トークン交換の時点で拒否されます（対象リポジトリは変数 `github_repository` で変更できます）。
- `rss-deployer` に付与するロールは次のとおりです。`*.setIamPolicy` を含むロールや `Editor`・`Owner` は付与しません。

| ロール | 付与先 | 用途 |
| --- | --- | --- |
| `roles/artifactregistry.writer` | Artifact Registry `rss` | イメージの push |
| `roles/run.developer` | Cloud Run サービス `rss-web`・ジョブ `rss-crawl` | イメージの更新 |
| `roles/iam.serviceAccountUser` | サービスアカウント `rss-web`・`rss-crawl` | 各実行用サービスアカウントでリビジョン・ジョブを動かす |
| `roles/iam.workloadIdentityUser` | `rss-deployer`（このリポジトリの Workload Identity から） | GitHub Actions からの権限借用 |

#### 初回の設定

1. `infra/` で `terraform plan` を実行して追加分（Workload Identity プール・プロバイダ、`rss-deployer` とそのロール、`sts.googleapis.com`・`iamcredentials.googleapis.com` の有効化）を確認し、`terraform apply` します。
2. `terraform output` の値を、GitHub リポジトリの「Settings → Secrets and variables → Actions → Variables」にリポジトリ変数として登録します（秘密情報ではないため Secrets ではなく Variables を使います）。

| リポジトリ変数 | 設定する値 |
| --- | --- |
| `GCP_PROJECT_ID` | Google Cloud のプロジェクト ID |
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | `terraform output -raw github_actions_workload_identity_provider` |
| `GCP_DEPLOY_SERVICE_ACCOUNT` | `terraform output -raw github_actions_deploy_service_account` |

- Workload Identity のプールや IAM の変更は反映まで数分かかることがあります。apply 直後のデプロイが認証エラーになった場合は、少し待ってから失敗したジョブを再実行してください。
- Workload Identity プールは削除後 30 日間、同じ ID（`github-actions`）で作り直せません。

#### デプロイの確認

- GitHub の「Actions」タブで `Deploy` ワークフローが成功していることを確認します（変数が未設定の場合は最初のステップでエラーになります）。
- `gcloud run services describe rss-web --region us-central1 --format='value(spec.template.spec.containers[0].image)'` と `gcloud run jobs describe rss-crawl --region us-central1 --format='value(spec.template.spec.template.spec.containers[0].image)'` が、push したコミットの SHA をタグに持つイメージを指していることを確認します。
- `rss-web` の URL を開いて記事一覧が表示されることを確認します。ジョブも確かめる場合は `gcloud run jobs execute rss-crawl --region us-central1 --wait` を実行します。
- `rss-deployer` にユーザー管理の鍵がないこと（`gcloud iam service-accounts keys list --iam-account=rss-deployer@<PROJECT_ID>.iam.gserviceaccount.com --managed-by=user` が 0 件）と、`infra/` で `terraform plan` を実行して差分が出ないことを確認します。

#### 手元からデプロイする場合

GitHub Actions を使わずに手元からデプロイする場合は、自分のアカウント（`gcloud auth login`）で次を実行します。Cloud Run は `linux/amd64` で動くため、Apple Silicon 等でも `--platform linux/amd64` を付けてビルドします。

```sh
PROJECT_ID=<PROJECT_ID>
IMAGE=us-central1-docker.pkg.dev/${PROJECT_ID}/rss/app:$(git rev-parse --short HEAD)

gcloud auth configure-docker us-central1-docker.pkg.dev
docker build --platform linux/amd64 -f packages/server/Dockerfile -t "$IMAGE" .
docker push "$IMAGE"
gcloud run services update rss-web --project "$PROJECT_ID" --region us-central1 --image "$IMAGE"
gcloud run jobs update rss-crawl --project "$PROJECT_ID" --region us-central1 --image "$IMAGE"
```

### 5. Artifact Registry クリーンアップポリシーのドライラン確認

初回構築時は安全のため `artifact_registry_cleanup_dry_run = true`（既定値）で適用されます。`DELETE`（`tag_state = "ANY"`, `older_than = "0s"`）と `KEEP`（直近 3 世代）の組み合わせにより、ドライラン解除後は直近 3 世代のみ保持されます。

1. イメージを何度か push した後、Google Cloud Console の Artifact Registry（または Cloud Logging のドライランログ）で削除対象となるイメージ・保持される直近 3 世代に問題がないか確認します。
2. 問題なければ `infra/terraform.tfvars` の `artifact_registry_cleanup_dry_run = false` に変更し、再適用します。
   ```sh
   terraform plan
   terraform apply
   ```

### 6. Terraform 設計上の仕様確認事項（調査結果）

| 項目 | 調査結果・実装への反映 |
| --- | --- |
| Cloud Run への直接 IAP 設定 | `hashicorp/google >= 6.31.0` で `google_cloud_run_v2_service` に `launch_stage = "BETA"`・`iap_enabled = true` を設定し、`google_iap_web_cloud_run_service_iam_member` で `roles/iap.httpsResourceAccessor` を付与可能。さらに IAP サービスエージェント（`service-<PROJECT_NUMBER>@gcp-sa-iap.iam.gserviceaccount.com`）へ `google_cloud_run_v2_service_iam_member` で `roles/run.invoker` を付与しないと認証後に 403 Forbidden になるため `infra/cloud_run.tf` で設定済み。 |
| `roles/run.invoker` でのジョブ実行 | `google_cloud_run_v2_job_iam_member` で `rss-crawl` に `roles/run.invoker` を付与し、Cloud Scheduler の `http_target`（POST `https://<region>-run.googleapis.com/apis/run.googleapis.com/v1/namespaces/<project_id>/jobs/<job_name>:run` + `oauth_token`）から起動可能。 |
| ジョブでの `/app/bin/crawl` 指定 | `google_cloud_run_v2_job` の `template.template.containers.command = ["/app/bin/crawl"]` で ENTRYPOINT を上書き可能（実機実行は統合 Dockerfile 対応後）。 |
| ジョブタイムアウト既定値 | Cloud Run ジョブの既定値は 10 分（600 秒）。本構成では `timeout = "300s"`（5 分）を明示指定。 |
| OAuth 同意画面の「本番環境」化 | 組織なしプロジェクトの External 同意画面でも「本番環境（In Production）」へ公開可能。基本スコープ（`openid`, `email`, `profile`）のみなら Google 審査不要で「テスト」モードの 7 日間リフレッシュトークン失効を回避できる（最終的な画面挙動は Cloud Console 実機で確認する）。 |
| Firestore の `us-central1` 作成 | `google_firestore_database` で `location_id = "us-central1"`, `type = "FIRESTORE_NATIVE"` として単一リージョンに作成可能。 |
