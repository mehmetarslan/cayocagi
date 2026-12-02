#!/usr/bin/env python3
"""google-services.json dosyasından lib/firebase_options.dart değerlerini doldurur.

Kullanım:  python3 scripts/firebase_config.py google-services.json
"""
import json
import re
import sys
from pathlib import Path

PACKAGE = "com.mehmetarslan.cayocagi"


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    info = data["project_info"]
    clients = [
        c for c in data["client"]
        if c["client_info"]["android_client_info"]["package_name"] == PACKAGE
    ]
    if not clients:
        sys.exit(f"google-services.json içinde {PACKAGE} paketi bulunamadı.")
    client = clients[0]
    web_ids = [
        o["client_id"] for o in client.get("oauth_client", []) if o.get("client_type") == 3
    ]
    if not web_ids:
        sys.exit(
            "Google girişi için web client ID bulunamadı. Firebase konsolunda "
            "Authentication > Google sağlayıcısını etkinleştirip dosyayı yeniden indirin."
        )
    values = {
        "apiKey": client["api_key"][0]["current_key"],
        "appId": client["client_info"]["mobilesdk_app_id"],
        "messagingSenderId": info["project_number"],
        "projectId": info["project_id"],
        "storageBucket": info.get("storage_bucket", ""),
        "googleServerClientId": web_ids[0],
    }
    target = Path(__file__).resolve().parent.parent / "lib" / "firebase_options.dart"
    text = target.read_text(encoding="utf-8")
    for key, value in values.items():
        text, n = re.subn(
            rf"(static const {key} = )'[^']*';", rf"\g<1>'{value}';", text
        )
        if n != 1:
            sys.exit(f"{key} alanı firebase_options.dart içinde bulunamadı.")
    target.write_text(text, encoding="utf-8")
    print(f"✓ {target} güncellendi (proje: {values['projectId']})")


if __name__ == "__main__":
    main()
