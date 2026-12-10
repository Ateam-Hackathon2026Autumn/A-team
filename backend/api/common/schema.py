"""API の定義書（OpenAPI）を作るための共通部品

定義書は backend/openapi.yaml。コード（views と serializers）から作るので、手では書かない。
    python manage.py spectacular --file openapi.yaml --validate --fail-on-warn

フロントの型（frontend/src/api/schema.d.ts）は、この定義書から作る。
バックエンドの項目名や型を変えると定義書が変わり、フロントの型が変わり、合わなくなった箇所が型エラーになる。
"""
from django.conf import settings
from drf_spectacular.extensions import OpenApiAuthenticationExtension
from rest_framework import serializers

# 定義書に載せる API のパス。
# いまは「形をきちんと書いた API」だけを載せている。新しく載せるときは、
#   1. view のメソッドに @extend_schema で、リクエストとレスポンスのシリアライザーを書く
#   2. ここにパスを足す
#   3. 定義書とフロントの型を作り直す
CONTRACT_PATHS = {
    "/api/v1/orders",
    "/api/v1/guest/orders",
}


def only_contract_endpoints(endpoints):
    """定義書に載せる API を CONTRACT_PATHS だけに絞る（settings.SPECTACULAR_SETTINGS から呼ばれる）"""
    return [endpoint for endpoint in endpoints if endpoint[0] in CONTRACT_PATHS]


class ErrorResponseSerializer(serializers.Serializer):
    """共通エラー形式（api/common/exceptions.py）。定義書に載せるためだけに使う"""

    error_code = serializers.CharField(help_text="エラーの種類。例: VALIDATION_ERROR, QUOTE_CHANGED")
    error_msg = serializers.CharField(help_text="利用者に見せるメッセージ")
    details = serializers.DictField(required=False, help_text="400（入力エラー）のときだけ。項目名 → メッセージの一覧")


class SessionAuthenticationScheme(OpenApiAuthenticationExtension):
    """このアプリのセッション認証（api/common/authentication.py）を、定義書での書き方に対応させる

    クラスを定義するだけで登録される（このファイルは views から import される）。
    """

    target_class = "api.common.authentication.SessionAuthentication"
    name = "cookieAuth"

    def get_security_definition(self, auto_schema):
        return {"type": "apiKey", "in": "cookie", "name": settings.SESSION_COOKIE_NAME}
