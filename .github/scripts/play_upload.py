#!/usr/bin/env python3
"""
Sube el AAB de A Chess Way a Google Play (API oficial v3). Aquí solo «comprobar» o «internal»: producción se hace a mano.

Variables de entorno:
  PLAY_TOKEN   (opcional) token OAuth; si falta, se saca de GOOGLE_APPLICATION_CREDENTIALS (clave JSON)
  PLAY_TRACK   comprobar | internal | production
  VERSION_CODE (opcional) versionCode de un AAB que ya está en Google Play: se asigna a la pista sin subirlo otra vez
  AAB          ruta del .aab
  MAPPING      ruta del mapping.txt de R8 (opcional)
  NOTES_DIR    carpeta con las notas de la versión, un archivo por idioma (es-ES.txt, en-GB.txt…)

«comprobar» solo abre y cierra una edición: sirve para verificar que la cuenta de servicio tiene permiso sin subir nada.
"""
import glob
import json
import os
import sys
import urllib.error
import urllib.request

PKG = "com.pabloprieto.chessome"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PKG}"


def _token():
    if os.environ.get("PLAY_TOKEN"):
        return os.environ["PLAY_TOKEN"]
    # Con la clave JSON de la cuenta de servicio (sin la API IAM Credentials): se firma el JWT aquí.
    import google.auth
    import google.auth.transport.requests as tr
    cred, _ = google.auth.default(scopes=["https://www.googleapis.com/auth/androidpublisher"])
    cred.refresh(tr.Request())
    return cred.token


TOKEN = _token()
TRACK = os.environ.get("PLAY_TRACK", "comprobar")


def call(method, url, body=None, data=None, ctype="application/json", timeout=120):
    headers = {"Authorization": f"Bearer {TOKEN}"}
    payload = None
    if body is not None:
        payload = json.dumps(body).encode()
        headers["Content-Type"] = "application/json"
    elif data is not None:
        payload = data
        headers["Content-Type"] = ctype
    req = urllib.request.Request(url, data=payload, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            text = r.read().decode() or "{}"
            return json.loads(text)
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="ignore")
        raise RuntimeError(f"{method} {url.split('?')[0]} -> HTTP {e.code}: {detail[:1500]}") from None


def main():
    edit = call("POST", f"{API}/edits", body={})["id"]
    print(f"Edición abierta: {edit}")

    if TRACK == "comprobar":
        tracks = call("GET", f"{API}/edits/{edit}/tracks")
        for t in tracks.get("tracks", []):
            versions = [vc for r in t.get("releases", []) for vc in r.get("versionCodes", [])]
            print(f"  pista {t['track']}: {', '.join(versions) or '—'}")
        call("DELETE", f"{API}/edits/{edit}")
        print("OK: la cuenta de servicio tiene acceso a A Chess Way en Play Console.")
        return

    existing = os.environ.get("VERSION_CODE", "").strip()
    if existing:
        # El AAB ya está en Google Play (subido a otra pista): solo se asigna a esta, sin volver a subirlo.
        vc = int(existing)
        print(f"Usando el app bundle ya subido: versionCode {vc}")
    else:
        aab = os.environ["AAB"]
        print(f"Subiendo {aab} ({os.path.getsize(aab) // 1048576} MB)…")
        with open(aab, "rb") as f:
            bundle = call("POST", f"{UPLOAD}/edits/{edit}/bundles?uploadType=media", data=f.read(),
                          ctype="application/octet-stream", timeout=900)
        vc = bundle["versionCode"]
        print(f"App bundle subido: versionCode {vc}")

    mapping = os.environ.get("MAPPING")
    if not existing and mapping and os.path.isfile(mapping):
        try:
            with open(mapping, "rb") as f:
                call("POST", f"{UPLOAD}/edits/{edit}/apks/{vc}/deobfuscationFiles/proguard?uploadType=media",
                     data=f.read(), ctype="application/octet-stream", timeout=900)
            print("Mapping de R8 subido (informes de fallos legibles).")
        except Exception as e:  # no impide publicar
            print(f"::warning title=Mapping no subido::{e}")

    notes = []
    for path in sorted(glob.glob(os.path.join(os.environ.get("NOTES_DIR", "play/whatsnew"), "*.txt"))):
        text = open(path, encoding="utf-8").read().strip()
        if text:
            notes.append({"language": os.path.splitext(os.path.basename(path))[0], "text": text[:500]})
    release = {"versionCodes": [str(vc)], "status": "completed"}
    if notes:
        release["releaseNotes"] = notes
    call("PUT", f"{API}/edits/{edit}/tracks/{TRACK}", body={"track": TRACK, "releases": [release]})
    print(f"Versión {vc} preparada en la pista «{TRACK}» con notas en {len(notes)} idiomas.")

    try:
        call("POST", f"{API}/edits/{edit}:commit")
        print(f"ENVIADA: la versión {vc} está en «{TRACK}» y se ha enviado a revisión de Google.")
    except RuntimeError as e:
        if "changesNotSentForReview" not in str(e):
            raise
        # Google no deja enviarla a revisión automáticamente (p. ej., hay otros cambios pendientes): se guarda y hay
        # que pulsar «Enviar a revisión» en Resumen de publicación.
        call("POST", f"{API}/edits/{edit}:commit?changesNotSentForReview=true")
        print(f"::warning title=Falta enviar a revisión::La versión {vc} está guardada en «{TRACK}», pero Google pide "
              "enviarla a revisión a mano desde Play Console > Resumen de publicación.")


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(f"::error title=Subida a Google Play::{e}")
        sys.exit(1)
