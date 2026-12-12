package com.pabloprieto.ads;

import androidx.annotation.Keep;
import com.bytedance.sdk.openadsdk.api.PAGConstant;
import com.google.ads.mediation.pangle.PangleMediationAdapter;
import com.vungle.ads.VunglePrivacySettings;

/** Called from Godot after UMP and before MobileAds.initialize(). */
@Keep
public final class AdPrivacy {
    private AdPrivacy() {}

    public static boolean applyRestrictions() {
        try {
            VunglePrivacySettings.setCCPAStatus(false);
            PangleMediationAdapter.setPAConsent(
                    PAGConstant.PAGPAConsentType.PAG_PA_CONSENT_TYPE_NO_CONSENT);
            return true;
        } catch (RuntimeException | LinkageError unavailable) {
            return false;
        }
    }
}
