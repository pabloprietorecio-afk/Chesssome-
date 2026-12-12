"""Comprueba los adaptadores empaquetados en el APK o AAB final."""
import re
import struct
import sys
import zipfile

missing = {
    b"Lcom/pabloprieto/ads/AdPrivacy;",
    b"Lcom/google/ads/mediation/vungle/VungleMediationAdapter;",
    b"Lcom/vungle/ads/VunglePrivacySettings;",
    b"Lcom/google/ads/mediation/pangle/PangleMediationAdapter;",
    b"Lcom/bytedance/sdk/openadsdk/api/init/PAGConfig;",
    b"Lcom/google/ads/mediation/mintegral/MintegralMediationAdapter;",
    b"Lcom/mbridge/msdk/out/MBridgeSDKFactory;",
    b"Lcom/google/ads/mediation/applovin/AppLovinMediationAdapter;",
    b"Lcom/applovin/sdk/AppLovinSdk;",
    b"Lcom/google/ads/mediation/unity/UnityMediationAdapter;",
    b"Lcom/google/ads/mediation/facebook/FacebookMediationAdapter;",
    b"Lcom/unity3d/ads/UnityAds;",
    b"Lcom/facebook/ads/AudienceNetworkAds;",
}
def defined_classes(dex):
    """Recorre class_defs para distinguir implementaciones de meras referencias."""
    if not dex.startswith(b"dex\n"):
        raise ValueError("Cabecera DEX no válida")
    def uint(offset):
        return struct.unpack_from("<I", dex, offset)[0]
    strings, types = uint(60), uint(68)
    count, start = uint(96), uint(100)
    for offset in range(start, start + count * 32, 32):
        name_index = uint(types + uint(offset) * 4)
        pos = uint(strings + name_index * 4)
        while dex[pos] & 128:
            pos += 1
        pos += 1
        yield dex[pos:dex.index(b"\0", pos)]


with zipfile.ZipFile(sys.argv[1]) as archive:
    for name in archive.namelist():
        if re.fullmatch(r"(base/dex/)?classes[0-9]*[.]dex", name):
            dex = archive.read(name)
            missing.difference_update(defined_classes(dex))
if missing:
    sys.exit(f"Faltan clases de mediación: {sorted(missing)}")
print("OK Liftoff, Pangle, Mintegral, AppLovin, Unity Ads y Meta Audience Network con sus adaptadores")
