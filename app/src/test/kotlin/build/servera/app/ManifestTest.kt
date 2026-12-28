package build.servera.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.util.Properties

/** The manifest as the app is built with it, the libraries' own parts included. */
class ManifestTest {
    private val merged = Properties().run {
        load(checkNotNull(ManifestTest::class.java.getResourceAsStream("/com/android/tools/test_config.properties")))
        File(getProperty("android_merged_manifest")).readText()
    }

    /** The dashboard's page that asks for a passkey ends there. */
    @Test fun `the confirmation finds its way back`() = assertTrue("android:host=\"confirmed\"" in merged)

    /** Asking for the camera makes it a must, and Google Play would hide the app from tablets without one. */
    @Test fun `it can do without a camera`() =
        assertTrue(Regex("android:name=\"android.hardware.camera\"\\s+android:required=\"false\"").containsMatchIn(merged))

    @Test fun `no library can send its usage to its maker`() {
        assertTrue("the code reader is in the app", "MlKitComponentDiscoveryService" in merged)
        assertFalse("TransportBackendDiscovery" in merged)
        assertFalse("CctBackendFactory" in merged)
    }

    @Test fun `Google is asked for nothing before notifications are turned on`() {
        fun said(name: String) = Regex("android:name=\"$name\"\\s+android:value=\"(\\w+)\"").find(merged)?.groupValues?.get(1)
        assertEquals("false", said("firebase_messaging_auto_init_enabled"))
        // Without it the app asks for an address of the kind Google gives up.
        assertEquals("true", said("firebase_messaging_installation_id_enabled"))
        assertTrue("build.servera.app.push.PushService" in merged)
    }
}
