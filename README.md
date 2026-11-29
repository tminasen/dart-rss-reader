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
- Firestore の本番利用では、記事の並べ替え（`baseDate` 降順、`seq` 昇順）に複合インデックスが必要です（データベースとインデックスの作成はこのリポジトリの範囲外）。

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
