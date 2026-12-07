# ============================================
# DueDay Backend - Özel Yanıt Sınıfları
# ============================================
# Türkçe karakter desteği için UTF-8 zorunlu JSON yanıt sınıfı.
# ============================================

import json
from typing import Any

from fastapi.responses import JSONResponse


class UTF8JSONResponse(JSONResponse):
    """
    Türkçe karakterleri (ç, ğ, ı, ö, ş, ü) doğrudan karakter olarak döndüren
    özel JSON yanıt sınıfı.

    Varsayılan JSONResponse, Python'un json.dumps fonksiyonunu
    ensure_ascii=True ile kullanır. Bu durumda "ğ" → "\\u011f" gibi
    kaçış dizilerine dönüşür. Bu sınıf ensure_ascii=False kullanarak
    Türkçe karakterlerin bozulmadan iletilmesini sağlar.
    """
    media_type = "application/json; charset=utf-8"

    def render(self, content: Any) -> bytes:
        return json.dumps(
            content,
            ensure_ascii=False,
            allow_nan=False,
            indent=None,
            separators=(",", ":"),
        ).encode("utf-8")
