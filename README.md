# A-team

## 使用技術

| 技術 | バージョン |
| --- | --- |
| React | 19.3 |
| Vite | 8.3 |
| TypeScript | 6.0 |
| Tailwind CSS | 4.3 |
| Node.js | 24 LTS |
| Python | 3.13 |
| Django | 5.2 LTS |
| mysqlclient | 2.3 |
| MySQL | 8.4 LTS |
| Docker Compose | v2 |
| Pillow13.0 |
| django-storages 1.14.6 |
| boto3 1.43.115 |

## 起動手順

Docker Desktopを起動してから、以下を実行してください。

```bash
git clone https://github.com/Ateam-Hackathon2026Autumn/A-team.git
cd A-team
cp .env.example .env
docker compose up --build -d
docker compose exec backend python manage.py createsuperuser # 初回のみ実行
```


- フロントエンド: <http://localhost:5173>
- Django API: <http://localhost:8000/api/health/>
- Django管理画面（データ確認用）: <http://localhost:8000/api/django-admin/>（`createsuperuser` で作ったメールアドレスでログイン。削除はできない）

### フロントエンドのコード確認

`frontend/` で `npm run lint` を実行するとコードを検査できます。`npm run format` で整形し、`npm run format:check` で整形済みか確認できます。

### API の形を変えるとき（定義書と型の作り直し）

フロントとバックエンドの間の「API の形」は、`backend/openapi.yaml`（API の定義書）にまとめています。この定義書は手で書かず、バックエンドのコードから作ります。フロントの型（`frontend/src/api/schema.d.ts`）は、定義書から作ります。

```text
バックエンドのコード（views・serializers） → backend/openapi.yaml → frontend/src/api/schema.d.ts
```

定義書に載っている API のリクエスト・レスポンスを変えたら、次の 2 つを実行して、変わったファイルを一緒にコミットします。

```bash
docker compose exec backend python manage.py spectacular --file openapi.yaml --validate --fail-on-warn
docker compose exec frontend npm run gen:api
```

作り直したあと、フロントのコードが新しい形と合わなければ `npm run typecheck` でエラーになります。作り直しを忘れると CI が失敗します。

いま定義書に載っているのは、注文を作る API（`POST /api/v1/orders`・`POST /api/v1/guest/orders`）だけです。ほかの API を載せる手順は `backend/api/common/schema.py` の冒頭にあります。

### 開発用のデータ

カテゴリー・エリア・都道府県のマスタは Compose の起動時に投入されます。画面確認用の会員・商品などが必要な場合は `seed_dev` を実行します。
データを流し込んで本物のAPIに繋ぐフロー
# 1. 最新の dev を取る
git switch dev
git pull

# 2. 起動する（backend はマイグレーション後にマスタを投入する）
docker compose up --build -d

# 3. フロントの部品を入れ直す（frontend/package.jsonが変わった or 初めてpackage.jsonを取得した）
docker compose exec frontend npm install

# 4. 確認用の会員・商品・写真などを入れる（必要な場合）
docker compose exec backend python manage.py seed_dev

# 5. フロントを本物の API につなぐ
echo "VITE_USE_MOCK=false" > frontend/.env.development.local
docker compose restart frontend

# 6. 終わったら http://localhost:5173/products を開く

登録されたユーザー
| メールアドレス | 内容 |
| --- | --- |
| buyer1@example.com | 会員（注文・予約・応募・カートあり） |
| buyer2@example.com | 会員（購入なし） |
| applicant@example.com | 会員（生産者申請が審査中） |
| producer1@example.com | 生産者・山本農園（公開中） |
| producer2@example.com | 生産者・海風水産（公開中） |
| producer3@example.com | 生産者・牧ファーム（掲載停止中） |

パスワードは全員 `MarcheDev#2026` です（開発環境でだけ作られます）。

商品・生産者・体験の写真は `backend/marche/seed_images/` のもの（AI で作った確認用の画像）を使います。

画像は、`AWS_STORAGE_BUCKET_NAME` を設定していなければ `backend/media/` に保存され、<http://localhost:8000/media/> から表示されます（S3 の設定は不要です）。

モックに戻すには
frontend/.env.development.local を ture にして docker compose restart frontend

確認用データを消して入れ直す
docker compose exec backend python manage.py seed_dev --reset
