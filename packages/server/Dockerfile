FROM dart:3.14.1 AS build

WORKDIR /app

# pub workspaces の解決に必要な全パッケージの pubspec を先にコピーし依存キャッシュを効かせる
COPY pubspec.yaml pubspec.lock ./
COPY packages/shared/pubspec.yaml packages/shared/pubspec.yaml
COPY packages/server/pubspec.yaml packages/server/pubspec.yaml
COPY packages/web/pubspec.yaml packages/web/pubspec.yaml
RUN dart pub get --enforce-lockfile

RUN dart pub global activate jaspr_cli 0.24.0-beta.2
ENV PATH="${PATH}:/root/.pub-cache/bin"

COPY packages/shared packages/shared
COPY packages/server packages/server
COPY packages/web packages/web

# web は相対 URL（server と同一オリジン）で API を呼ぶため API_BASE_URL を空にしてビルドする
WORKDIR /app/packages/web
RUN jaspr build --dart-define=API_BASE_URL=

WORKDIR /app/packages/server
# sqlite3 パッケージが build hooks を使うため dart compile exe ではなく dart build cli でネイティブ資産ごとバンドルする
RUN dart build cli -t bin/server.dart -o /app/build/server \
  && dart build cli -t bin/crawl.dart -o /app/build/crawl \
  && dart build cli -t bin/healthcheck.dart -o /app/build/healthcheck

# 3 つの bundle を 1 つにまとめ、配信する 3 ファイルだけを public/ に置く。
# distroless にはシェルがないため、/data 用の空ディレクトリもここで作る。
RUN mkdir -p /app/dist/public /app/data \
  && cp -a /app/build/server/bundle/. /app/dist/ \
  && cp -a /app/build/crawl/bundle/. /app/dist/ \
  && cp -a /app/build/healthcheck/bundle/. /app/dist/ \
  && cp /app/packages/web/build/jaspr/index.html \
    /app/packages/web/build/jaspr/main.client.dart.js \
    /app/packages/web/build/jaspr/main.css \
    /app/dist/public/

FROM gcr.io/distroless/cc-debian12:nonroot

WORKDIR /app
COPY --from=build /app/dist/ /app/
COPY --from=build --chown=65532:65532 /app/data/ /data/

ENV HOST=0.0.0.0
ENV PORT=8080
ENV DATABASE_PATH=/data/rss_reader.db
ENV STATIC_DIR=/app/public

EXPOSE 8080

# exec 形式で起動し、docker compose down 時の SIGTERM を直接 Dart プロセスへ届ける
ENTRYPOINT ["/app/bin/server"]
