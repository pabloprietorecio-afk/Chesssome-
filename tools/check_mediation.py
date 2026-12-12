"""Comprueba los adaptadores empaquetados en el APK o AAB final."""
import re
import sys
import zipfile

missing = {
    b"Lcom/google/ads/mediation/unity/UnityMediationAdapter;",
    b"Lcom/google/ads/mediation/facebook/FacebookMediationAdapter;",
    b"Lcom/unity3d/ads/UnityAds;",
    b"Lcom/facebook/ads/AudienceNetworkAds;",
}
with zipfile.ZipFile(sys.argv[1]) as archive:
    for name in archive.namelist():
        if re.fullmatch(r"(base/dex/)?classes[0-9]*[.]dex", name):
            dex = archive.read(name)
            missing = {item for item in missing if item not in dex}
if missing:
    sys.exit(f"Faltan clases de mediación: {sorted(missing)}")
print("OK Unity Ads y Meta Audience Network con sus adaptadores")
